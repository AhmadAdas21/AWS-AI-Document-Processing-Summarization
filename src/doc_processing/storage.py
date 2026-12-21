"""S3 helpers for direct-to-bucket uploads."""

from __future__ import annotations

from typing import Any


def create_presigned_upload(
    s3_client: Any,
    *,
    bucket: str,
    key: str,
    content_type: str,
    file_size: int,
    expires_in: int,
) -> dict[str, Any]:
    """Return a pre-signed S3 POST for exactly one object.

    A POST policy (rather than a pre-signed PUT) lets S3 itself enforce the
    object key, the content type and the exact declared file size, so a client
    cannot upload a different or larger file with the URL it was given.

    The result has the shape ``{"url": str, "fields": dict[str, str]}``.
    """
    return s3_client.generate_presigned_post(
        Bucket=bucket,
        Key=key,
        Fields={"Content-Type": content_type},
        Conditions=[
            {"Content-Type": content_type},
            ["content-length-range", file_size, file_size],
        ],
        ExpiresIn=expires_in,
    )
