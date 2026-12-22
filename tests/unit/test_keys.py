import uuid

import pytest

from doc_processing.keys import build_object_key, new_document_id


def test_new_document_id_is_unique_uuid4() -> None:
    ids = {new_document_id() for _ in range(1000)}

    assert len(ids) == 1000
    assert all(uuid.UUID(value).version == 4 for value in ids)


def test_build_object_key_uses_only_server_values() -> None:
    document_id = new_document_id()

    key = build_object_key("uploads/", document_id, ".PDF")

    assert key == f"uploads/{document_id}/source.pdf"


@pytest.mark.parametrize("document_id", ["", "../etc", "not-a-uuid"])
def test_build_object_key_rejects_invalid_ids(document_id: str) -> None:
    with pytest.raises(ValueError):
        build_object_key("uploads", document_id, ".pdf")


@pytest.mark.parametrize("extension", ["pdf", "./x", ".p/f", ""])
def test_build_object_key_rejects_invalid_extensions(extension: str) -> None:
    with pytest.raises(ValueError):
        build_object_key("uploads", new_document_id(), extension)
