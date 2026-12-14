from datetime import timedelta

from django.test import TestCase, override_settings
from django.utils import timezone
from rest_framework.test import APIClient

from .models import CustomUser, OTPCode

PHONE = "0780000001"
PASSWORD = "mother-pass-1"


@override_settings(SMS_BACKEND="console")
class SignUpFlowTests(TestCase):
    def setUp(self):
        self.client = APIClient()

    def request_code(self, phone=PHONE):
        return self.client.post("/api/auth/request-otp/", {"phone_number": phone})

    def latest_code(self, phone=PHONE):
        return OTPCode.objects.filter(phone_number=phone).latest("created_at").code

    def verify(self, code, password=PASSWORD, phone=PHONE):
        return self.client.post(
            "/api/auth/verify-otp/",
            {"phone_number": phone, "code": code, "password": password},
        )

    def test_sign_up_ends_logged_in_with_the_chosen_password(self):
        self.assertEqual(self.request_code().status_code, 200)
        self.assertFalse(CustomUser.objects.filter(phone_number=PHONE).exists())

        response = self.verify(self.latest_code())
        self.assertEqual(response.status_code, 200)
        token = response.data["token"]

        user = CustomUser.objects.get(phone_number=PHONE)
        self.assertEqual(user.role, "woman")
        self.assertTrue(user.is_phone_verified)

        login = self.client.post(
            "/api/auth/login/", {"phone_number": PHONE, "password": PASSWORD}
        )
        self.assertEqual(login.status_code, 200)
        self.assertEqual(login.data["token"], token)

        me = self.client.get("/api/auth/me/", HTTP_AUTHORIZATION=f"Token {token}")
        self.assertEqual(me.data["role"], "woman")

    def test_wrong_code_is_rejected_and_creates_nothing(self):
        self.request_code()
        wrong = "000000" if self.latest_code() != "000000" else "111111"
        self.assertEqual(self.verify(wrong).status_code, 400)
        self.assertFalse(CustomUser.objects.filter(phone_number=PHONE).exists())

    def test_code_locks_after_five_wrong_guesses(self):
        self.request_code()
        real = self.latest_code()
        wrong = "000000" if real != "000000" else "111111"
        for _ in range(5):
            self.assertEqual(self.verify(wrong).status_code, 400)
        # Even the right code is refused now.
        self.assertEqual(self.verify(real).status_code, 429)
        self.assertFalse(CustomUser.objects.filter(phone_number=PHONE).exists())

    def test_new_code_replaces_the_old_one(self):
        self.request_code()
        first = self.latest_code()
        self.request_code()
        second = self.latest_code()
        if first != second:
            self.assertEqual(self.verify(first).status_code, 400)
        self.assertEqual(self.verify(second).status_code, 200)

    def test_expired_code_is_rejected(self):
        self.request_code()
        OTPCode.objects.update(expires_at=timezone.now() - timedelta(seconds=1))
        self.assertEqual(self.verify(self.latest_code()).status_code, 400)

    def test_short_password_is_rejected_without_using_the_code(self):
        self.request_code()
        code = self.latest_code()
        self.assertEqual(self.verify(code, password="123").status_code, 400)
        self.assertEqual(self.verify(code).status_code, 200)

    def test_at_most_three_codes_per_ten_minutes(self):
        for _ in range(3):
            self.assertEqual(self.request_code().status_code, 200)
        self.assertEqual(self.request_code().status_code, 429)


@override_settings(SMS_BACKEND="console")
class ExistingAccountTests(TestCase):
    def setUp(self):
        self.client = APIClient()

    def force_code(self, phone, code="123456"):
        OTPCode.objects.create(
            phone_number=phone,
            code=code,
            expires_at=timezone.now() + timedelta(minutes=5),
        )
        return code

    def test_registered_woman_cannot_sign_up_again(self):
        woman = CustomUser.objects.create_user(PHONE, "old-password", is_phone_verified=True)
        response = self.client.post("/api/auth/request-otp/", {"phone_number": PHONE})
        self.assertEqual(response.status_code, 400)
        self.assertFalse(OTPCode.objects.exists())

        # Even with a valid code in hand, the password must not change.
        code = self.force_code(PHONE)
        response = self.client.post(
            "/api/auth/verify-otp/",
            {"phone_number": PHONE, "code": code, "password": "attacker-pass"},
        )
        self.assertEqual(response.status_code, 400)
        woman.refresh_from_db()
        self.assertTrue(woman.check_password("old-password"))

    def test_staff_account_is_never_touched(self):
        # createsuperuser leaves is_phone_verified False, which must not
        # make an admin look like an unfinished sign-up.
        admin = CustomUser.objects.create_superuser("0780000009", "admin-password")
        self.assertFalse(admin.is_phone_verified)

        response = self.client.post(
            "/api/auth/request-otp/", {"phone_number": "0780000009"}
        )
        self.assertEqual(response.status_code, 400)

        code = self.force_code("0780000009")
        response = self.client.post(
            "/api/auth/verify-otp/",
            {"phone_number": "0780000009", "code": code, "password": "attacker-pass"},
        )
        self.assertEqual(response.status_code, 400)
        admin.refresh_from_db()
        self.assertTrue(admin.check_password("admin-password"))
        self.assertEqual(admin.role, "admin")

    def test_half_registered_woman_can_finish_signing_up(self):
        # Verified but no password: left over from the old three-step flow.
        CustomUser.objects.create_user(PHONE, None, is_phone_verified=True)
        self.assertEqual(
            self.client.post("/api/auth/request-otp/", {"phone_number": PHONE}).status_code,
            200,
        )
        code = OTPCode.objects.latest("created_at").code
        response = self.client.post(
            "/api/auth/verify-otp/",
            {"phone_number": PHONE, "code": code, "password": "fresh-password"},
        )
        self.assertEqual(response.status_code, 200)
        self.assertTrue(CustomUser.objects.get(phone_number=PHONE).check_password("fresh-password"))

    def test_set_password_endpoint_is_gone(self):
        CustomUser.objects.create_user(PHONE, None, is_phone_verified=True)
        response = self.client.post(
            "/api/auth/set-password/",
            {"phone_number": PHONE, "password": "attacker-pass"},
        )
        self.assertEqual(response.status_code, 404)

    def test_unverified_admin_can_still_log_in(self):
        CustomUser.objects.create_superuser("0780000009", "admin-password")
        response = self.client.post(
            "/api/auth/login/",
            {"phone_number": "0780000009", "password": "admin-password"},
        )
        self.assertEqual(response.status_code, 200)


@override_settings(SMS_BACKEND="console")
class DevQuickLoginTests(TestCase):
    def setUp(self):
        self.client = APIClient()

    @override_settings(DEV_QUICK_LOGIN=False)
    def test_off_means_404(self):
        # How production behaves. (The Docker setup turns the feature on.)
        self.assertEqual(self.client.get("/api/auth/dev-login/").status_code, 404)
        response = self.client.post("/api/auth/dev-login/", {"key": "admin"})
        self.assertEqual(response.status_code, 404)
        self.assertFalse(CustomUser.objects.exists())

    @override_settings(DEV_QUICK_LOGIN=True)
    def test_lists_the_test_users_and_creates_them(self):
        users = self.client.get("/api/auth/dev-login/").data["users"]
        self.assertEqual(
            {u["key"]: u["role"] for u in users},
            {
                "mother-new": "woman",
                "mother-pregnant": "woman",
                "midwife": "midwife",
                "admin": "admin",
            },
        )
        self.assertEqual(CustomUser.objects.count(), 4)
        # Listing again must not duplicate them.
        self.client.get("/api/auth/dev-login/")
        self.assertEqual(CustomUser.objects.count(), 4)

    @override_settings(DEV_QUICK_LOGIN=True)
    def test_each_test_user_gets_a_working_token(self):
        for key, role in [
            ("mother-new", "woman"),
            ("mother-pregnant", "woman"),
            ("midwife", "midwife"),
            ("admin", "admin"),
        ]:
            response = self.client.post("/api/auth/dev-login/", {"key": key})
            self.assertEqual(response.status_code, 200, key)
            me = self.client.get(
                "/api/auth/me/", HTTP_AUTHORIZATION=f"Token {response.data['token']}"
            )
            self.assertEqual(me.data["role"], role)

    @override_settings(DEV_QUICK_LOGIN=True)
    def test_mother_states_match_their_labels(self):
        def active(key):
            token = self.client.post("/api/auth/dev-login/", {"key": key}).data["token"]
            return self.client.get(
                "/api/pregnancy/active/", HTTP_AUTHORIZATION=f"Token {token}"
            )

        self.assertEqual(active("mother-new").status_code, 404)
        pregnant = active("mother-pregnant")
        self.assertEqual(pregnant.status_code, 200)
        self.assertEqual(pregnant.data["current_week"], 10)
        # Logging in again keeps her record instead of duplicating it.
        active("mother-pregnant")
        from pregnancy.models import ANCVisit, Pregnancy

        self.assertEqual(Pregnancy.objects.count(), 1)
        self.assertEqual(ANCVisit.objects.count(), 1)

    @override_settings(DEV_QUICK_LOGIN=True)
    def test_new_mother_is_reset_to_empty_each_time(self):
        self.client.post("/api/auth/dev-login/", {"key": "mother-new"})
        from pregnancy.models import Pregnancy

        woman = CustomUser.objects.get(phone_number="0700000101")
        Pregnancy.objects.create(
            woman=woman, full_name="x", age=20, gravida=1, parity=0,
            lmp_date=timezone.localdate(),
        )
        self.client.post("/api/auth/dev-login/", {"key": "mother-new"})
        self.assertFalse(Pregnancy.objects.filter(woman=woman).exists())

    @override_settings(DEV_QUICK_LOGIN=True)
    def test_never_hands_out_a_real_accounts_token(self):
        CustomUser.objects.create_user("0700000201", "real-password", is_phone_verified=True)
        response = self.client.post("/api/auth/dev-login/", {"key": "midwife"})
        self.assertEqual(response.status_code, 404)

    @override_settings(DEV_QUICK_LOGIN=True)
    def test_unknown_key_and_stale_token(self):
        self.assertEqual(
            self.client.post("/api/auth/dev-login/", {"key": "nope"}).status_code, 404
        )
        # A leftover token in the browser must not break the login links.
        response = self.client.get(
            "/api/auth/dev-login/", HTTP_AUTHORIZATION="Token stale-token"
        )
        self.assertEqual(response.status_code, 200)


@override_settings(SMS_BACKEND="console")
class PhoneAndPasswordTypingTests(TestCase):
    """People type numbers and passwords in many ways; all must work."""

    def setUp(self):
        self.client = APIClient()
        self.user = CustomUser(phone_number=PHONE, role="woman", is_phone_verified=True)
        self.user.set_password(PASSWORD)
        self.user.save()

    def login(self, phone, password=PASSWORD):
        return self.client.post(
            "/api/auth/login/", {"phone_number": phone, "password": password}
        )

    def test_same_number_typed_any_usual_way_logs_in(self):
        for typed in (
            "0780000001",
            " 0780000001 ",
            "078 000 0001",
            "078-000-0001",
            "+250780000001",
            "+250 780 000 001",
            "250780000001",
        ):
            response = self.login(typed)
            self.assertEqual(response.status_code, 200, typed)
            self.assertEqual(response.data["phone_number"], PHONE)

    def test_login_returns_the_role_so_the_app_can_refuse_staff(self):
        self.assertEqual(self.login(PHONE).data["role"], "woman")
        staff = CustomUser(phone_number="0780000002", role="midwife")
        staff.set_password("staff-pass-1")
        staff.save()
        self.assertEqual(self.login("0780000002", "staff-pass-1").data["role"], "midwife")

    def test_account_saved_in_plus_250_form_is_still_found(self):
        old = CustomUser(phone_number="+250780000003", role="woman")
        old.set_password(PASSWORD)
        old.save()
        self.assertEqual(self.login("0780000003").status_code, 200)

    def test_garbage_number_is_still_rejected(self):
        self.assertEqual(self.login("12345").status_code, 400)
        self.assertEqual(self.login("0680000001").status_code, 400)

    def test_password_with_spaces_is_not_altered(self):
        spaced = CustomUser(phone_number="0780000004", role="woman")
        spaced.set_password("  two spaces  ")
        spaced.save()
        self.assertEqual(self.login("0780000004", "  two spaces  ").status_code, 200)
        self.assertEqual(self.login("0780000004", "two spaces").status_code, 401)

    def test_stray_space_after_a_password_still_logs_in(self):
        self.assertEqual(self.login(PHONE, PASSWORD + " ").status_code, 200)

    def test_sign_up_with_a_spaced_number_stores_the_canonical_one(self):
        self.client.post("/api/auth/request-otp/", {"phone_number": "078 000 0009"})
        code = OTPCode.objects.get(phone_number="0780000009").code
        response = self.client.post(
            "/api/auth/verify-otp/",
            {"phone_number": "+250780000009", "code": code, "password": PASSWORD},
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["role"], "woman")
        self.assertTrue(CustomUser.objects.filter(phone_number="0780000009").exists())

    def test_cannot_sign_up_again_with_another_spelling_of_an_existing_number(self):
        response = self.client.post(
            "/api/auth/request-otp/", {"phone_number": "+250780000001"}
        )
        self.assertEqual(response.status_code, 400)
