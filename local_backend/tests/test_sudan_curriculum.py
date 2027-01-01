from __future__ import annotations

from dataclasses import replace

from fastapi.testclient import TestClient

from local_backend.app import config, main as main_module, rag_store
from local_backend.app.curriculum_store import get_sudan_primary_catalog


def test_sudan_primary_curriculum_catalog_and_filters() -> None:
    app = main_module.create_app(replace(config.settings, enable_local_tools=False))
    client = TestClient(app)

    res = client.get("/curriculum/sudan/primary")
    assert res.status_code == 200
    data = res.json()
    assert data["total_grades"] == 6
    assert data["total_subjects"] >= 35
    assert data["total_items"] > 100
    assert len(data["grades"]) == 6

    grade_nums = [g["grade"] for g in data["grades"]]
    assert grade_nums == [1, 2, 3, 4, 5, 6]

    for g in data["grades"]:
        for s in g["subjects"]:
            for it in s["items"]:
                assert it["id"]
                assert it["title"]
                assert it["kind"] in {"book", "solution", "exam", "summary"}
                assert it["download_url"].startswith("https://")
                assert "local_rel_path" not in it

    # Filter by grade=1
    res_g1 = client.get("/curriculum/sudan/primary", params={"grade": 1})
    assert res_g1.status_code == 200
    assert res_g1.json()["total_grades"] == 1
    assert res_g1.json()["grades"][0]["grade"] == 1

    # Filter by kind=book
    res_books = client.get("/curriculum/sudan/primary", params={"kind": "book"})
    assert res_books.status_code == 200
    for g in res_books.json()["grades"]:
        for s in g["subjects"]:
            for it in s["items"]:
                assert it["kind"] == "book"

    # Search by Arabic query
    res_q = client.get("/curriculum/sudan/primary", params={"q": "اللغة العربية"})
    assert res_q.status_code == 200
    assert res_q.json()["total_items"] >= 1


def test_sudan_primary_curriculum_rag_integration_and_item_route() -> None:
    catalog = get_sudan_primary_catalog()
    indexed_item = None
    for g in catalog["grades"]:
        for s in g["subjects"]:
            for it in s["items"]:
                if it.get("has_rag"):
                    indexed_item = it
                    break
            if indexed_item:
                break
        if indexed_item:
            break

    assert indexed_item is not None, "Expected at least one RAG-indexed curriculum item"

    meta, chunks, context = rag_store.retrieve_rag_context(
        user_id="test-user",
        doc_id=indexed_item["rag_doc_id"],
        query="اللغة العربية رياضيات علوم",
        top_k=4,
    )
    assert meta is not None
    assert len(chunks) >= 1
    assert len(context) >= 20

    app = main_module.create_app(replace(config.settings, enable_local_tools=False))
    client = TestClient(app)

    item_res = client.get(f"/curriculum/sudan/primary/items/{indexed_item['id']}")
    assert item_res.status_code == 200
    body = item_res.json()
    assert body["item"]["id"] == indexed_item["id"]
    assert len(body["excerpts"]) >= 1

    missing = client.get("/curriculum/sudan/primary/items/does_not_exist_123")
    assert missing.status_code == 404
