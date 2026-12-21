"""Document identifiers and collision-safe S3 object keys."""

from __future__ import annotations

import uuid


def new_document_id() -> str:
    """Return a new random document identifier (UUID4)."""
    return str(uuid.uuid4())


def build_object_key(prefix: str, document_id: str, extension: str) -> str:
    """Return the S3 key for a document's original upload.

    The key is derived only from server-generated values, never from the
    client-supplied file name, so it cannot collide or be used for path
    traversal: ``<prefix>/<document_id>/source<extension>``.
    """
    parsed_id = uuid.UUID(document_id)
    if not extension.startswith(".") or not extension[1:].isalnum():
        raise ValueError(f"Invalid file extension: {extension!r}")
    return f"{prefix.strip('/')}/{parsed_id}/source{extension.lower()}"
