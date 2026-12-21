import base64
import json
import uuid

import pytest
import requests

from doc_processing.handlers.upload_url import handler
from tests.conftest import BUCKET

PDF_BYTES = b"%PDF-1.7\n%test document\n"


def make_event(body: object, *, base64_encoded: bool = False) -> dict:
    raw = body if isinstance(body, str) else json.dumps(body)
    if base64_encoded:
        raw = base64.b64encode(raw.encode()).decode()
    return {
        "version": "2.0",
        "routeKey": "POST /documents/upload-url",
        "body": raw,
        "isBase64Encoded": base64_encoded,
    }


def valid_body(**overrides: object) -> dict:
    return {
        "file_name": "report.pdf",
        "content_type": "application/pdf",
        "file_size": len(PDF_BYTES),
        **overrides,
    }


def test_creates_record_and_presigned_post(aws_resources: dict, lambda_context: object) -> None:
    response = handler(make_event(valid_body()), lambda_context)

    assert response["statusCode"] == 201
    assert response["headers"]["Content-Type"] == "application/json"
    body = json.loads(response["body"])

    document_id = body["document_id"]
    assert uuid.UUID(document_id).version == 4
    assert body["status"] == "PENDING_UPLOAD"
    assert body["upload_method"] == "POST"
    assert body["expires_in"] == 900
    assert BUCKET in body["upload_url"]
    expected_key = f"uploads/{document_id}/source.pdf"
    assert body["upload_fields"]["key"] == expected_key
    assert body["upload_fields"]["Content-Type"] == "application/pdf"

    item = aws_resources["table"].get_item(Key={"document_id": document_id})["Item"]
    assert item["status"] == "PENDING_UPLOAD"
    assert item["file_name"] == "report.pdf"
    assert item["file_size"] == len(PDF_BYTES)
    assert item["s3_bucket"] == BUCKET
    assert item["s3_key"] == expected_key
    assert item["created_at"] == item["updated_at"]
    assert item["created_at"].endswith("Z")


def test_client_can_upload_with_returned_post(aws_resources: dict, lambda_context: object) -> None:
    body = json.loads(handler(make_event(valid_body()), lambda_context)["body"])

    upload = requests.post(
        body["upload_url"],
        data=body["upload_fields"],
        files={"file": ("report.pdf", PDF_BYTES, "application/pdf")},
        timeout=10,
    )

    assert upload.status_code in (200, 201, 204)
    stored = aws_resources["s3"].get_object(Bucket=BUCKET, Key=body["upload_fields"]["key"])
    assert stored["Body"].read() == PDF_BYTES


def test_accepts_base64_encoded_body(aws_resources: dict, lambda_context: object) -> None:
    response = handler(make_event(valid_body(), base64_encoded=True), lambda_context)

    assert response["statusCode"] == 201


@pytest.mark.parametrize(
    ("event", "message"),
    [
        ({"body": None}, "Request body is required"),
        ({"body": "{not json"}, "valid JSON"),
        ({"body": "!!!", "isBase64Encoded": True}, "base64"),
        ({"body": json.dumps({"x": "y" * 5000})}, "at most"),
    ],
)
def test_malformed_bodies_return_400(
    aws_resources: dict, lambda_context: object, event: dict, message: str
) -> None:
    response = handler(event, lambda_context)

    assert response["statusCode"] == 400
    error = json.loads(response["body"])["error"]
    assert error["code"] == "VALIDATION_ERROR"
    assert message in error["message"]
    assert error["request_id"] == "test-request-id"


def test_validation_error_returns_field_and_writes_nothing(
    aws_resources: dict, lambda_context: object
) -> None:
    response = handler(make_event(valid_body(file_name="malware.exe")), lambda_context)

    assert response["statusCode"] == 400
    assert json.loads(response["body"])["error"]["field"] == "file_name"
    assert aws_resources["table"].scan()["Count"] == 0


def test_file_larger_than_limit_is_rejected(
    aws_resources: dict, lambda_context: object, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setenv("MAX_UPLOAD_BYTES", "10")

    response = handler(make_event(valid_body(file_size=11)), lambda_context)

    assert response["statusCode"] == 400
    assert json.loads(response["body"])["error"]["field"] == "file_size"


def test_missing_configuration_returns_500(
    aws_resources: dict, lambda_context: object, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.delenv("DOCUMENTS_TABLE")

    response = handler(make_event(valid_body()), lambda_context)

    assert response["statusCode"] == 500
    error = json.loads(response["body"])["error"]
    assert error["code"] == "INTERNAL_ERROR"
    assert "DOCUMENTS_TABLE" not in error["message"]


def test_dynamodb_failure_returns_500(aws_resources: dict, lambda_context: object) -> None:
    aws_resources["table"].delete()

    response = handler(make_event(valid_body()), lambda_context)

    assert response["statusCode"] == 500
    assert json.loads(response["body"])["error"]["code"] == "INTERNAL_ERROR"
