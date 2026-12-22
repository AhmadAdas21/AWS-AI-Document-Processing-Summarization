import pytest

from doc_processing.config import (
    DEFAULT_MAX_UPLOAD_BYTES,
    DEFAULT_UPLOAD_URL_EXPIRY_SECONDS,
    ConfigurationError,
    Settings,
)

BASE_ENV = {"DOCUMENTS_BUCKET": "bucket", "DOCUMENTS_TABLE": "table"}


def test_defaults_are_applied() -> None:
    settings = Settings.from_env(BASE_ENV)

    assert settings.documents_bucket == "bucket"
    assert settings.documents_table == "table"
    assert settings.upload_prefix == "uploads"
    assert settings.upload_url_expiry_seconds == DEFAULT_UPLOAD_URL_EXPIRY_SECONDS
    assert settings.max_upload_bytes == DEFAULT_MAX_UPLOAD_BYTES


def test_overrides_are_read_and_prefix_is_trimmed() -> None:
    env = {
        **BASE_ENV,
        "UPLOAD_PREFIX": "/incoming/",
        "UPLOAD_URL_EXPIRY_SECONDS": "300",
        "MAX_UPLOAD_BYTES": "1024",
    }

    settings = Settings.from_env(env)

    assert settings.upload_prefix == "incoming"
    assert settings.upload_url_expiry_seconds == 300
    assert settings.max_upload_bytes == 1024


@pytest.mark.parametrize("missing", ["DOCUMENTS_BUCKET", "DOCUMENTS_TABLE"])
def test_required_variables(missing: str) -> None:
    env = {key: value for key, value in BASE_ENV.items() if key != missing}

    with pytest.raises(ConfigurationError, match=missing):
        Settings.from_env(env)


@pytest.mark.parametrize(
    ("name", "value"),
    [
        ("UPLOAD_URL_EXPIRY_SECONDS", "abc"),
        ("UPLOAD_URL_EXPIRY_SECONDS", "10"),
        ("UPLOAD_URL_EXPIRY_SECONDS", "7200"),
        ("MAX_UPLOAD_BYTES", "0"),
        ("UPLOAD_PREFIX", "/"),
    ],
)
def test_invalid_values_are_rejected(name: str, value: str) -> None:
    with pytest.raises(ConfigurationError, match=name):
        Settings.from_env({**BASE_ENV, name: value})
