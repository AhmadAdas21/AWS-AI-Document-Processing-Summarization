import pytest

from doc_processing.validation import (
    MAX_FILE_NAME_LENGTH,
    ValidationError,
    parse_upload_request,
)

MAX_BYTES = 1_000_000
PDF = "application/pdf"


def payload(**overrides: object) -> dict:
    return {"file_name": "report.pdf", "content_type": PDF, "file_size": 1234, **overrides}


def test_valid_pdf_request() -> None:
    request = parse_upload_request(payload(), MAX_BYTES)

    assert request.file_name == "report.pdf"
    assert request.content_type == PDF
    assert request.file_size == 1234
    assert request.extension == ".pdf"


@pytest.mark.parametrize(
    ("file_name", "content_type", "extension"),
    [
        ("Notes.TXT", "text/plain; charset=utf-8", ".txt"),
        (
            "تقرير.docx",
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
            ".docx",
        ),
        ("  spaced name.pdf  ", "APPLICATION/PDF", ".pdf"),
    ],
)
def test_supported_types_are_normalized(file_name: str, content_type: str, extension: str) -> None:
    request = parse_upload_request(
        payload(file_name=file_name, content_type=content_type), MAX_BYTES
    )

    assert request.extension == extension
    assert request.file_name == file_name.strip()
    assert ";" not in request.content_type


def test_file_size_at_limit_is_accepted() -> None:
    assert parse_upload_request(payload(file_size=MAX_BYTES), MAX_BYTES).file_size == MAX_BYTES


@pytest.mark.parametrize("body", [None, [], "text", 42])
def test_body_must_be_an_object(body: object) -> None:
    with pytest.raises(ValidationError, match="JSON object"):
        parse_upload_request(body, MAX_BYTES)


@pytest.mark.parametrize("field", ["file_name", "content_type", "file_size"])
def test_required_fields(field: str) -> None:
    data = payload()
    del data[field]

    with pytest.raises(ValidationError) as excinfo:
        parse_upload_request(data, MAX_BYTES)

    assert excinfo.value.field == field


def test_unexpected_fields_are_rejected() -> None:
    with pytest.raises(ValidationError, match="Unexpected field"):
        parse_upload_request(payload(bucket="other-bucket"), MAX_BYTES)


@pytest.mark.parametrize(
    "file_name",
    [
        "",
        "   ",
        123,
        "../secret.pdf",
        "folder/report.pdf",
        "folder\\report.pdf",
        ".hidden.pdf",
        "bad\x00name.pdf",
        "line\nbreak.pdf",
        "a" * (MAX_FILE_NAME_LENGTH - 3) + ".pdf",
    ],
)
def test_invalid_file_names(file_name: object) -> None:
    with pytest.raises(ValidationError) as excinfo:
        parse_upload_request(payload(file_name=file_name), MAX_BYTES)

    assert excinfo.value.field == "file_name"


@pytest.mark.parametrize("file_name", ["report", "report.exe", "report.pdf.exe", "image.png"])
def test_unsupported_extensions(file_name: str) -> None:
    with pytest.raises(ValidationError, match="Unsupported file extension"):
        parse_upload_request(payload(file_name=file_name), MAX_BYTES)


@pytest.mark.parametrize("content_type", ["text/plain", "application/octet-stream", "", None])
def test_content_type_must_match_extension(content_type: object) -> None:
    with pytest.raises(ValidationError) as excinfo:
        parse_upload_request(payload(content_type=content_type), MAX_BYTES)

    assert excinfo.value.field == "content_type"


@pytest.mark.parametrize("file_size", [0, -1, MAX_BYTES + 1, 1.5, "100", True, None])
def test_invalid_file_sizes(file_size: object) -> None:
    with pytest.raises(ValidationError) as excinfo:
        parse_upload_request(payload(file_size=file_size), MAX_BYTES)

    assert excinfo.value.field == "file_size"
