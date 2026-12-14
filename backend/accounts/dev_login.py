"""
Click-to-log-in test users for local development.

Disabled unless settings.DEV_QUICK_LOGIN is true, which needs DEBUG on and
DEV_QUICK_LOGIN=true in the environment (docker-compose.yml sets it; the
Render config does not). When disabled both endpoints answer 404, which is
how the apps know to hide their "test users" links. These accounts have no
password, so the links are the only way in.
"""
from datetime import timedelta
from decimal import Decimal

from django.conf import settings
from django.http import Http404
from django.utils import timezone
from rest_framework.authtoken.models import Token
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import CustomUser

TEST_USERS = {
    "mother-new": {
        "phone_number": "0700000101",
        "role": "woman",
        "full_name": "Test Mother (new)",
        "label": "Mother, no pregnancy record yet",
    },
    "mother-pregnant": {
        "phone_number": "0700000102",
        "role": "woman",
        "full_name": "Test Mother (pregnant)",
        "label": "Mother, 10 weeks pregnant, 1 ANC visit",
    },
    "midwife": {
        "phone_number": "0700000201",
        "role": "midwife",
        "full_name": "Test Midwife",
        "label": "Midwife",
    },
    "admin": {
        "phone_number": "0700000301",
        "role": "admin",
        "full_name": "Test Admin",
        "label": "Admin",
    },
}


def _require_enabled():
    if not settings.DEV_QUICK_LOGIN:
        raise Http404


def _ensure_user(spec):
    user = CustomUser.objects.filter(phone_number=spec["phone_number"]).first()
    if user is None:
        create = {
            "woman": CustomUser.objects.create_user,
            "midwife": CustomUser.objects.create_midwife,
            "admin": CustomUser.objects.create_superuser,
        }[spec["role"]]
        user = create(
            spec["phone_number"],
            None,
            full_name=spec["full_name"],
            is_phone_verified=True,
        )
    elif user.role != spec["role"]:
        # A real account already uses this number: never hand out its token.
        raise Http404
    return user


def _prepare(key, user):
    """Put the test account in the state its label promises."""
    from pregnancy.models import ANCVisit, Pregnancy  # avoids an import cycle

    if key == "mother-new":
        Pregnancy.objects.filter(woman=user).delete()
    elif key == "mother-pregnant":
        if not Pregnancy.objects.filter(woman=user, is_active=True).exists():
            lmp = timezone.localdate() - timedelta(weeks=10)
            pregnancy = Pregnancy.objects.create(
                woman=user,
                full_name=user.full_name,
                age=26,
                gravida=2,
                parity=1,
                lmp_date=lmp,
            )
            ANCVisit.objects.create(
                pregnancy=pregnancy,
                visit_number=1,
                visit_date=lmp + timedelta(weeks=8),
                mother_weight_kg=Decimal("62.5"),
                mother_height_cm=Decimal("160.0"),
                next_visit_date=lmp + timedelta(weeks=16),
            )


class DevLoginView(APIView):
    permission_classes = [AllowAny]
    # A stale token in the browser must not turn this into a 401.
    authentication_classes = []

    def get(self, request):
        """List the test users (creating any that are missing)."""
        _require_enabled()
        users = []
        for key, spec in TEST_USERS.items():
            _ensure_user(spec)
            users.append(
                {
                    "key": key,
                    "label": spec["label"],
                    "role": spec["role"],
                    "phone_number": spec["phone_number"],
                }
            )
        return Response({"users": users})

    def post(self, request):
        """Log in as one test user: returns a token like /login/ does."""
        _require_enabled()
        key = request.data.get("key")
        spec = TEST_USERS.get(key)
        if spec is None:
            raise Http404
        user = _ensure_user(spec)
        _prepare(key, user)
        token, _ = Token.objects.get_or_create(user=user)
        return Response(
            {
                "token": token.key,
                "phone_number": user.phone_number,
                "role": user.role,
            }
        )
