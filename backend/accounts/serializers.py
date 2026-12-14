import re

from rest_framework import serializers

# Simple, deliberately loose Rwandan phone format: +250XXXXXXXXX (12 digits
# after the +) or 07XXXXXXXX (10 digits starting with 07).
PHONE_REGEX = re.compile(r"^(\+250\d{9}|07\d{8})$")


def normalize_phone(value):
    """One canonical form (07XXXXXXXX) for a number typed any usual way:
    spaces, dashes, brackets, +250 or 250 prefix. Anything else is returned
    cleaned but unchanged, for validation to reject."""
    cleaned = re.sub(r"[\s\-().]", "", str(value))
    if re.fullmatch(r"\+?250\d{9}", cleaned):
        return "0" + cleaned[-9:]
    return cleaned


def phone_variants(value):
    """Every stored spelling of the same number, so accounts saved before
    numbers were normalised (+250...) can still be found."""
    local = normalize_phone(value)
    if re.fullmatch(r"0\d{9}", local):
        return [local, "+250" + local[1:]]
    return [local]


def validate_phone_number(value):
    if not PHONE_REGEX.match(value):
        raise serializers.ValidationError(
            "Enter a valid Rwandan phone number, e.g. +2507XXXXXXXX or 07XXXXXXXX."
        )
    return value


class PhoneField(serializers.CharField):
    """Accepts a number as people type it and hands the view the canonical
    07XXXXXXXX form."""

    def __init__(self, **kwargs):
        kwargs.setdefault("max_length", 20)
        super().__init__(**kwargs)
        self.validators.append(validate_phone_number)

    def to_internal_value(self, data):
        return normalize_phone(super().to_internal_value(data))


def validate_password_length(value):
    if len(value) < 6:
        raise serializers.ValidationError("Password must be at least 6 characters.")
    return value


class RequestOTPSerializer(serializers.Serializer):
    phone_number = PhoneField()


class VerifyOTPSerializer(serializers.Serializer):
    """The password is chosen on the first sign-up screen and sent together
    with the code, so it only takes effect for whoever holds the code."""

    phone_number = PhoneField()
    code = serializers.CharField(max_length=6)
    password = serializers.CharField(
        trim_whitespace=False, validators=[validate_password_length]
    )


class LoginSerializer(serializers.Serializer):
    phone_number = PhoneField()
    password = serializers.CharField(trim_whitespace=False)


class CreateWomanSerializer(serializers.Serializer):
    phone_number = PhoneField()
    full_name = serializers.CharField(
        max_length=150, required=False, allow_blank=True, default=""
    )


class CreateStaffSerializer(serializers.Serializer):
    phone_number = PhoneField()
    # Women self-register via OTP; staff accounts are created here.
    role = serializers.ChoiceField(choices=["midwife", "chw", "admin"])
    full_name = serializers.CharField(
        max_length=150, required=False, allow_blank=True, default=""
    )
