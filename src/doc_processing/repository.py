"""Persistence of document records in DynamoDB."""

from __future__ import annotations

from typing import Any

from botocore.exceptions import ClientError

from doc_processing.models import DocumentRecord


class DocumentAlreadyExistsError(RuntimeError):
    """Raised when a document with the same ID is already stored."""


class DocumentRepository:
    """Reads and writes document records in a DynamoDB table."""

    def __init__(self, table: Any) -> None:
        # ``table`` is a boto3 ``dynamodb.Table`` resource.
        self._table = table

    def create(self, record: DocumentRecord) -> None:
        """Insert a new record, refusing to overwrite an existing document."""
        try:
            self._table.put_item(
                Item=record.to_item(),
                ConditionExpression="attribute_not_exists(document_id)",
            )
        except ClientError as exc:
            if exc.response.get("Error", {}).get("Code") == "ConditionalCheckFailedException":
                raise DocumentAlreadyExistsError(record.document_id) from exc
            raise
