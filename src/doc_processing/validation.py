"""Validation rules for upload requests."""

from __future__ import annotations

import unicodedata
from dataclasses import dataclass
from pathlib import PurePosixPath
from typing import Any

# Supported file extensions and the single content type accepted for each.
SUPPORTED_FILE_TYPES: dict[str, str] = {
    ".pdf": "application/pdf",
    ".txt": "text/plain",
    ".docx": "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
}

MAX_FILE_NAME_LENGTH = 255

REQUIRED_FIELDS = ("file_name", "content_type", "file_size")
ALLOWED_FIELDS = frozenset(REQUIRED_FIELDS)


class ValidationError(ValueError):
    """Raised when a client request is invalid."""

    def __init__(self, message: str, field: str | None = None) -> None:
        super().__init__(message)
        self.message = message
        self.field = field


@dataclass(frozen=True)
class UploadRequest:
    """A validated request for a pre-signed upload."""

    file_name: str
    content_type: str
    file_size: int
    extension: str


def parse_upload_request(payload: Any, max_upload_bytes: int) -> UploadRequest:
    """Validate the JSON payload of an upload-url request."""
    if not isinstance(payload, dict):
        raise ValidationError("Request body must be a JSON object")

    unexpected = sorted(set(payload) - ALLOWED_FIELDS)
    if unexpected:
        raise ValidationError(f"Unexpected field(s): {', '.join(unexpected)}")

    for field in REQUIRED_FIELDS:
        if field not in payload:
            raise ValidationError(f"Field '{field}' is required", field=field)

    file_name = validate_file_name(payload["file_name"])
    extension = PurePosixPath(file_name).suffix.lower()
    expected_content_type = SUPPORTED_FILE_TYPES.get(extension)
    if expected_content_type is None:
        supported = ", ".join(sorted(SUPPORTED_FILE_TYPES))
        raise ValidationError(
            f"Unsupported file extension '{extension or '(none)'}'. Supported: {supported}",
            field="file_name",
        )

    content_type = _normalize_content_type(payload["content_type"])
    if content_type != expected_content_type:
        raise ValidationError(
            f"Content type '{content_type}' does not match extension '{extension}'; "
            f"expected '{expected_content_type}'",
            field="content_type",
        )

    file_size = validate_file_size(payload["file_size"], max_upload_bytes)

    return UploadRequest(
        file_name=file_name,
        content_type=content_type,
        file_size=file_size,
        extension=extension,
    )


def validate_file_name(value: Any) -> str:
    """Return a clean file name or raise :class:`ValidationError`.

    The name is only stored as metadata; it is never used in the S3 object key.
    Path separators, traversal segments and control characters are rejected.
    """
    if not isinstance(value, str):
        raise ValidationError("Field 'file_name' must be a string", field="file_name")

    file_name = unicodedata.normalize("NFC", value.strip())
    if not file_name:
        raise ValidationError("Field 'file_name' must not be empty", field="file_name")
    if len(file_name) > MAX_FILE_NAME_LENGTH:
        raise ValidationError(
            f"Field 'file_name' must be at most {MAX_FILE_NAME_LENGTH} characters",
            field="file_name",
        )
    if "/" in file_name or "\\" in file_name:
        raise ValidationError(
            "Field 'file_name' must not contain path separators", field="file_name"
        )
    if file_name in {".", ".."} or file_name.startswith("."):
        raise ValidationError("Field 'file_name' must not be a hidden file", field="file_name")
    if any(unicodedata.category(char).startswith("C") for char in file_name):
        raise ValidationError(
            "Field 'file_name' must not contain control characters", field="file_name"
        )
    return file_name


def validate_file_size(value: Any, max_upload_bytes: int) -> int:
    """Return the declared file size or raise :class:`ValidationError`."""
    # bool is a subclass of int, so reject it explicitly.
    if isinstance(value, bool) or not isinstance(value, int):
        raise ValidationError("Field 'file_size' must be an integer", field="file_size")
    if value <= 0:
        raise ValidationError("Field 'file_size' must be greater than zero", field="file_size")
    if value > max_upload_bytes:
        raise ValidationError(
            f"Field 'file_size' exceeds the maximum of {max_upload_bytes} bytes",
            field="file_size",
        )
    return value


def _normalize_content_type(value: Any) -> str:
    if not isinstance(value, str) or not value.strip():
        raise ValidationError(
            "Field 'content_type' must be a non-empty string", field="content_type"
        )
    # Drop parameters such as "; charset=utf-8" and compare case-insensitively.
    return value.split(";", 1)[0].strip().lower()
