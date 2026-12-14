import secrets
import string
from datetime import timedelta

from django.db.models import F
from django.utils import timezone
from rest_framework import status
from rest_framework.authtoken.models import Token
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import CustomUser, OTPCode
from .permissions import IsAdmin, IsMidwife
from .serializers import (
    CreateStaffSerializer,
    CreateWomanSerializer,
    LoginSerializer,
    RequestOTPSerializer,
    VerifyOTPSerializer,
    phone_variants,
)
from .sms import send_sms


def generate_temp_password():
    return "".join(
        secrets.choice(string.ascii_letters + string.digits) for _ in range(8)
    )

OTP_VALIDITY_MINUTES = 5
OTP_RATE_LIMIT_WINDOW_MINUTES = 10
OTP_RATE_LIMIT_MAX = 3
OTP_MAX_WRONG_GUESSES = 5

ACCOUNT_EXISTS_ERROR = "An account with this phone number already exists. Please log in."


def registration_blocked(user):
    """
    True if signing up must leave this account alone: staff accounts, and
    women who already have a working password. A woman left half-registered
    (verified, no password) may sign up again.
    """
    if user is None:
        return False
    if user.role != "woman":
        return True
    return user.is_phone_verified and user.has_usable_password()


class RequestOTPView(APIView):
    """Start sign-up (or ask for a new code): text a code to the number."""

    permission_classes = [AllowAny]

    def post(self, request):
        serializer = RequestOTPSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        phone_number = serializer.validated_data["phone_number"]

        existing = CustomUser.objects.filter(phone_number__in=phone_variants(phone_number)).first()
        if registration_blocked(existing):
            return Response(
                {"error": ACCOUNT_EXISTS_ERROR},
                status=status.HTTP_400_BAD_REQUEST,
            )

        window_start = timezone.now() - timedelta(minutes=OTP_RATE_LIMIT_WINDOW_MINUTES)
        recent_count = OTPCode.objects.filter(
            phone_number=phone_number, created_at__gte=window_start
        ).count()
        if recent_count >= OTP_RATE_LIMIT_MAX:
            return Response(
                {"error": "Too many OTP requests. Please try again later."},
                status=status.HTTP_429_TOO_MANY_REQUESTS,
            )

        # Only the newest code works.
        OTPCode.objects.filter(phone_number=phone_number, is_used=False).update(
            is_used=True
        )
        code = f"{secrets.randbelow(1_000_000):06d}"
        now = timezone.now()
        OTPCode.objects.create(
            phone_number=phone_number,
            code=code,
            expires_at=now + timedelta(minutes=OTP_VALIDITY_MINUTES),
        )
        send_sms(phone_number, f"Your kibasumba verification code is {code}. It expires in 5 minutes.")

        return Response({"message": "OTP sent"}, status=status.HTTP_200_OK)


class VerifyOTPView(APIView):
    """Finish sign-up: check the code, set the password, log the woman in."""

    permission_classes = [AllowAny]

    def post(self, request):
        serializer = VerifyOTPSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        phone_number = serializer.validated_data["phone_number"]
        code = serializer.validated_data["code"]
        password = serializer.validated_data["password"]

        otp = (
            OTPCode.objects.filter(phone_number=phone_number, is_used=False)
            .order_by("-created_at")
            .first()
        )
        if otp is None or not otp.is_valid():
            return Response(
                {"error": "Invalid or expired OTP code."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if otp.attempts >= OTP_MAX_WRONG_GUESSES:
            return Response(
                {"error": "Too many wrong codes. Please request a new one."},
                status=status.HTTP_429_TOO_MANY_REQUESTS,
            )
        if not secrets.compare_digest(otp.code, code):
            OTPCode.objects.filter(pk=otp.pk).update(attempts=F("attempts") + 1)
            return Response(
                {"error": "Invalid or expired OTP code."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        # Checked again here: the account may have appeared since the code
        # was sent (for example a midwife registered her).
        user = CustomUser.objects.filter(phone_number__in=phone_variants(phone_number)).first()
        if registration_blocked(user):
            return Response(
                {"error": ACCOUNT_EXISTS_ERROR},
                status=status.HTTP_400_BAD_REQUEST,
            )

        otp.is_used = True
        otp.save(update_fields=["is_used"])

        # Self-registering users are always women.
        if user is None:
            user = CustomUser(phone_number=phone_number, role="woman")
        user.set_password(password)
        user.is_phone_verified = True
        user.save()

        token, _ = Token.objects.get_or_create(user=user)
        return Response(
            {"token": token.key, "phone_number": user.phone_number, "role": user.role},
            status=status.HTTP_200_OK,
        )


class LoginView(APIView):
    permission_classes = [AllowAny]

    def post(self, request):
        serializer = LoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        phone_number = serializer.validated_data["phone_number"]
        password = serializer.validated_data["password"]

        user = CustomUser.objects.filter(phone_number__in=phone_variants(phone_number)).first()
        # Older accounts were saved with surrounding spaces stripped, so a
        # password typed with a stray space still has to work for them.
        if user is None or not (
            user.check_password(password) or user.check_password(password.strip())
        ):
            return Response(
                {"error": "Invalid phone number or password."},
                status=status.HTTP_401_UNAUTHORIZED,
            )

        token, _ = Token.objects.get_or_create(user=user)
        return Response(
            {"token": token.key, "phone_number": user.phone_number, "role": user.role},
            status=status.HTTP_200_OK,
        )


class CreateStaffView(APIView):
    permission_classes = [IsAuthenticated, IsAdmin]

    def post(self, request):
        serializer = CreateStaffSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        phone_number = serializer.validated_data["phone_number"]
        role = serializer.validated_data["role"]
        full_name = serializer.validated_data["full_name"]

        if CustomUser.objects.filter(phone_number__in=phone_variants(phone_number)).exists():
            return Response(
                {"error": "A user with this phone number already exists."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        temp_password = generate_temp_password()
        create_by_role = {
            "midwife": CustomUser.objects.create_midwife,
            "chw": CustomUser.objects.create_chw,
            "admin": CustomUser.objects.create_superuser,
        }
        create_by_role[role](
            phone_number,
            temp_password,
            full_name=full_name,
            is_phone_verified=True,
        )

        send_sms(
            phone_number,
            f"Konti yawe ya kibasumba yakozwe. Ijambo ry'ibanga ry'agateganyo: "
            f"{temp_password}",
        )

        # The temp password travels only by SMS, never in the response.
        return Response(
            {
                "message": "Staff account created",
                "phone_number": phone_number,
                "role": role,
            },
            status=status.HTTP_201_CREATED,
        )


class CreateWomanView(APIView):
    """Midwife registers a woman at the clinic (Sprint 4 React admin)."""

    permission_classes = [IsAuthenticated, IsMidwife]

    def post(self, request):
        serializer = CreateWomanSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        phone_number = serializer.validated_data["phone_number"]
        full_name = serializer.validated_data["full_name"]

        existing = CustomUser.objects.filter(phone_number__in=phone_variants(phone_number)).first()
        if existing is not None:
            if existing.role != "woman":
                return Response(
                    {"error": "Iyi nimero ni iy'umukozi w'ubuzima, si umubyeyi."},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            return Response(
                {
                    "already_exists": True,
                    "phone_number": existing.phone_number,
                    "full_name": existing.full_name,
                },
                status=status.HTTP_200_OK,
            )

        temp_password = generate_temp_password()
        CustomUser.objects.create_user(
            phone_number,
            temp_password,
            full_name=full_name,
            is_phone_verified=True,
        )
        send_sms(
            phone_number,
            f"Konti yawe ya kibasumba yakozwe n'umuganga. "
            f"Ijambo ry'ibanga ry'agateganyo: {temp_password}",
        )

        # The temp password travels only by SMS, never in the response.
        return Response(
            {
                "already_exists": False,
                "phone_number": phone_number,
                "full_name": full_name,
            },
            status=status.HTTP_201_CREATED,
        )


class MeView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        user = request.user
        return Response(
            {
                "phone_number": user.phone_number,
                "full_name": user.full_name,
                "role": user.role,
                "preferred_language": user.preferred_language,
                "is_phone_verified": user.is_phone_verified,
            }
        )
