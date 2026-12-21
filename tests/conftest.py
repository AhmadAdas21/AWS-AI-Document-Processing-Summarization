"""Shared fixtures: fake AWS credentials and mocked S3 / DynamoDB resources."""

from __future__ import annotations

from collections.abc import Iterator

import boto3
import pytest
from moto import mock_aws

from doc_processing.handlers import upload_url

REGION = "eu-central-1"
BUCKET = "test-documents-bucket"
TABLE = "test-documents"


@pytest.fixture(autouse=True)
def aws_environment(monkeypatch: pytest.MonkeyPatch) -> None:
    """Never let tests reach a real AWS account."""
    for name in ("AWS_PROFILE", "AWS_DEFAULT_PROFILE", "AWS_SESSION_TOKEN"):
        monkeypatch.delenv(name, raising=False)
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    monkeypatch.setenv("AWS_REGION", REGION)
    monkeypatch.setenv("AWS_DEFAULT_REGION", REGION)
    monkeypatch.setenv("DOCUMENTS_BUCKET", BUCKET)
    monkeypatch.setenv("DOCUMENTS_TABLE", TABLE)
    for name in ("UPLOAD_PREFIX", "UPLOAD_URL_EXPIRY_SECONDS", "MAX_UPLOAD_BYTES"):
        monkeypatch.delenv(name, raising=False)


@pytest.fixture
def aws_resources(aws_environment: None) -> Iterator[dict]:
    """Mocked bucket and table matching the Terraform definitions."""
    with mock_aws():
        s3 = boto3.client("s3", region_name=REGION)
        s3.create_bucket(Bucket=BUCKET, CreateBucketConfiguration={"LocationConstraint": REGION})
        dynamodb = boto3.resource("dynamodb", region_name=REGION)
        table = dynamodb.create_table(
            TableName=TABLE,
            KeySchema=[{"AttributeName": "document_id", "KeyType": "HASH"}],
            AttributeDefinitions=[{"AttributeName": "document_id", "AttributeType": "S"}],
            BillingMode="PAY_PER_REQUEST",
        )
        upload_url._default_dependencies.cache_clear()
        yield {"s3": s3, "table": table}
        upload_url._default_dependencies.cache_clear()


@pytest.fixture
def lambda_context() -> object:
    class Context:
        aws_request_id = "test-request-id"
        function_name = "upload-url"

    return Context()
