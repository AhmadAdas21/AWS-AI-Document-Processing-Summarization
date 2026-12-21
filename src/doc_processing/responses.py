"""Consistent API Gateway (HTTP API, payload v2) responses."""

from __future__ import annotations

import json
from typing import Any

_DEFAULT_HEADERS = {
    "Content-Type": "application/json",
    "Cache-Control": "no-store",
}


def json_response(status_code: int, body: Any) -> dict[str, Any]:
    """Return an API Gateway proxy response with a JSON body."""
    return {
        "statusCode": status_code,
        "headers": dict(_DEFAULT_HEADERS),
        "body": json.dumps(body, ensure_ascii=False),
    }


def error_response(
    status_code: int,
    code: str,
    message: str,
    *,
    field: str | None = None,
    request_id: str | None = None,
) -> dict[str, Any]:
    """Return a JSON error response using the project's error schema."""
    error: dict[str, Any] = {"code": code, "message": message}
    if field is not None:
        error["field"] = field
    if request_id is not None:
        error["request_id"] = request_id
    return json_response(status_code, {"error": error})
