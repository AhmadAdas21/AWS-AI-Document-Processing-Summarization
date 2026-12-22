"""Runtime configuration loaded from environment variables.

Every Lambda function reads its settings through :class:`Settings` so that
configuration is validated once, in one place, with clear error messages.
"""

from __future__ import annotations

import os
from collections.abc import Mapping
from dataclasses import dataclass

DEFAULT_UPLOAD_PREFIX = "uploads"
DEFAULT_UPLOAD_URL_EXPIRY_SECONDS = 900
DEFAULT_MAX_UPLOAD_BYTES = 20 * 1024 * 1024  # 20 MiB

MIN_UPLOAD_URL_EXPIRY_SECONDS = 60
MAX_UPLOAD_URL_EXPIRY_SECONDS = 3600
# A single S3 POST upload is limited to 5 GiB.
MAX_ALLOWED_UPLOAD_BYTES = 5 * 1024 * 1024 * 1024


class ConfigurationError(RuntimeError):
    """Raised when required configuration is missing or invalid."""


@dataclass(frozen=True)
class Settings:
    """Validated runtime settings."""

    documents_bucket: str
    documents_table: str
    upload_prefix: str = DEFAULT_UPLOAD_PREFIX
    upload_url_expiry_seconds: int = DEFAULT_UPLOAD_URL_EXPIRY_SECONDS
    max_upload_bytes: int = DEFAULT_MAX_UPLOAD_BYTES

    @classmethod
    def from_env(cls, env: Mapping[str, str] | None = None) -> Settings:
        """Build settings from environment variables (``os.environ`` by default)."""
        env = os.environ if env is None else env

        upload_prefix = env.get("UPLOAD_PREFIX", DEFAULT_UPLOAD_PREFIX).strip().strip("/")
        if not upload_prefix:
            raise ConfigurationError("UPLOAD_PREFIX must not be empty")

        return cls(
            documents_bucket=_required(env, "DOCUMENTS_BUCKET"),
            documents_table=_required(env, "DOCUMENTS_TABLE"),
            upload_prefix=upload_prefix,
            upload_url_expiry_seconds=_bounded_int(
                env,
                "UPLOAD_URL_EXPIRY_SECONDS",
                default=DEFAULT_UPLOAD_URL_EXPIRY_SECONDS,
                minimum=MIN_UPLOAD_URL_EXPIRY_SECONDS,
                maximum=MAX_UPLOAD_URL_EXPIRY_SECONDS,
            ),
            max_upload_bytes=_bounded_int(
                env,
                "MAX_UPLOAD_BYTES",
                default=DEFAULT_MAX_UPLOAD_BYTES,
                minimum=1,
                maximum=MAX_ALLOWED_UPLOAD_BYTES,
            ),
        )


def _required(env: Mapping[str, str], name: str) -> str:
    value = env.get(name, "").strip()
    if not value:
        raise ConfigurationError(f"Environment variable {name} is required")
    return value


def _bounded_int(
    env: Mapping[str, str], name: str, *, default: int, minimum: int, maximum: int
) -> int:
    raw = env.get(name)
    if raw is None or not raw.strip():
        return default
    try:
        value = int(raw)
    except ValueError as exc:
        raise ConfigurationError(f"Environment variable {name} must be an integer") from exc
    if not minimum <= value <= maximum:
        raise ConfigurationError(
            f"Environment variable {name} must be between {minimum} and {maximum}"
        )
    return value
