"""Lambda handler for ``POST /documents/upload-url``.

Validates the request, creates a ``PENDING_UPLOAD`` record in DynamoDB and
returns a short-lived pre-signed S3 POST the client uses to upload the file.
"""

from __future__ import annotations

import base64
import binascii
import json
import logging
import os
from dataclasses import dataclass
from datetime import UTC, datetime
from functools import lru_cache
from typing import Any

import boto3
from botocore.config import Config
from botocore.exceptions import BotoCoreError, ClientError

from doc_processing.config import ConfigurationError, Settings
from doc_processing.keys import build_object_key, new_document_id
from doc_processing.models import DocumentRecord, DocumentStatus
from doc_processing.repository import DocumentAlreadyExistsError, DocumentRepository
from doc_processing.responses import error_response, json_response
from doc_processing.storage import create_presigned_upload
from doc_processing.validation import ValidationError, parse_upload_request

logger = logging.getLogger(__name__)

MAX_REQUEST_BODY_BYTES = 4096


@dataclass(frozen=True)
class Dependencies:
    """External collaborators of the handler, injectable for tests."""

    settings: Settings
    repository: DocumentRepository
    s3_client: Any


@lru_cache(maxsize=1)
def _default_dependencies() -> Dependencies:
    """Create AWS clients once per Lambda execution environment."""
    settings = Settings.from_env()
    region = os.environ.get("AWS_REGION")
    dynamodb = boto3.resource("dynamodb", region_name=region)
    s3_client = boto3.client(
        "s3",
        region_name=region,
        config=Config(signature_version="s3v4", s3={"addressing_style": "virtual"}),
    )
    return Dependencies(
        settings=settings,
        repository=DocumentRepository(dynamodb.Table(settings.documents_table)),
        s3_client=s3_client,
    )


def handler(event: dict[str, Any], context: Any) -> dict[str, Any]:
    """Lambda entry point."""
    request_id = getattr(context, "aws_request_id", None)
    try:
        dependencies = _default_dependencies()
    except ConfigurationError:
        logger.exception("Invalid function configuration", extra={"request_id": request_id})
        return error_response(
            500, "INTERNAL_ERROR", "The service is misconfigured", request_id=request_id
        )
    return handle_upload_url_request(event, dependencies, request_id=request_id)


def handle_upload_url_request(
    event: dict[str, Any], dependencies: Dependencies, *, request_id: str | None = None
) -> dict[str, Any]:
    """Process one upload-url request with the given dependencies."""
    settings = dependencies.settings

    try:
        payload = _parse_json_body(event)
        upload_request = parse_upload_request(payload, settings.max_upload_bytes)
    except ValidationError as exc:
        logger.info(
            "Rejected upload-url request",
            extra={"request_id": request_id, "reason": exc.message, "field": exc.field},
        )
        return error_response(
            400, "VALIDATION_ERROR", exc.message, field=exc.field, request_id=request_id
        )

    document_id = new_document_id()
    s3_key = build_object_key(settings.upload_prefix, document_id, upload_request.extension)
    now = datetime.now(UTC).isoformat(timespec="milliseconds").replace("+00:00", "Z")

    record = DocumentRecord(
        document_id=document_id,
        status=DocumentStatus.PENDING_UPLOAD,
        file_name=upload_request.file_name,
        content_type=upload_request.content_type,
        file_size=upload_request.file_size,
        s3_bucket=settings.documents_bucket,
        s3_key=s3_key,
        created_at=now,
        updated_at=now,
    )

    try:
        dependencies.repository.create(record)
        presigned = create_presigned_upload(
            dependencies.s3_client,
            bucket=settings.documents_bucket,
            key=s3_key,
            content_type=upload_request.content_type,
            file_size=upload_request.file_size,
            expires_in=settings.upload_url_expiry_seconds,
        )
    except (DocumentAlreadyExistsError, ClientError, BotoCoreError):
        logger.exception(
            "Failed to create upload URL",
            extra={"request_id": request_id, "document_id": document_id},
        )
        return error_response(
            500, "INTERNAL_ERROR", "Could not create the upload URL", request_id=request_id
        )

    logger.info(
        "Created upload URL",
        extra={
            "request_id": request_id,
            "document_id": document_id,
            "content_type": upload_request.content_type,
            "file_size": upload_request.file_size,
        },
    )

    return json_response(
        201,
        {
            "document_id": document_id,
            "status": DocumentStatus.PENDING_UPLOAD.value,
            "upload_url": presigned["url"],
            "upload_method": "POST",
            "upload_fields": presigned["fields"],
            "expires_in": settings.upload_url_expiry_seconds,
        },
    )


def _parse_json_body(event: dict[str, Any]) -> Any:
    body = event.get("body")
    if body is None or body == "":
        raise ValidationError("Request body is required")

    if event.get("isBase64Encoded"):
        try:
            raw = base64.b64decode(body, validate=True)
        except (binascii.Error, ValueError) as exc:
            raise ValidationError("Request body is not valid base64") from exc
    else:
        raw = body.encode("utf-8")

    if len(raw) > MAX_REQUEST_BODY_BYTES:
        raise ValidationError(f"Request body must be at most {MAX_REQUEST_BODY_BYTES} bytes")

    try:
        return json.loads(raw)
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ValidationError("Request body must be valid JSON") from exc
