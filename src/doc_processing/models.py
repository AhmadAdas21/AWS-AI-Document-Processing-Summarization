"""Domain models shared by the processing pipeline."""

from __future__ import annotations

from dataclasses import dataclass
from enum import StrEnum
from typing import Any


class DocumentStatus(StrEnum):
    """Lifecycle states of a document processing job."""

    PENDING_UPLOAD = "PENDING_UPLOAD"
    UPLOADED = "UPLOADED"
    QUEUED = "QUEUED"
    PROCESSING = "PROCESSING"
    COMPLETED = "COMPLETED"
    FAILED = "FAILED"


@dataclass(frozen=True)
class DocumentRecord:
    """Metadata stored in DynamoDB for every document."""

    document_id: str
    status: DocumentStatus
    file_name: str
    content_type: str
    file_size: int
    s3_bucket: str
    s3_key: str
    created_at: str
    updated_at: str

    def to_item(self) -> dict[str, Any]:
        """Serialize the record into a DynamoDB item."""
        return {
            "document_id": self.document_id,
            "status": self.status.value,
            "file_name": self.file_name,
            "content_type": self.content_type,
            "file_size": self.file_size,
            "s3_bucket": self.s3_bucket,
            "s3_key": self.s3_key,
            "created_at": self.created_at,
            "updated_at": self.updated_at,
        }
