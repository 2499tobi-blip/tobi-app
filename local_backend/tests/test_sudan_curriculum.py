from __future__ import annotations

from dataclasses import replace

from fastapi.testclient import TestClient

from local_backend.app import config, main as main_module, rag_store
from local_backend.app.curriculum_store import (
    get_sudan_primary_catalog,
    get_sudan_secondary_catalog,
)


def test_sudan_primary_curriculum_catalog_and_filters() -> None:
    app = main_module.create_app(replace(config.settings, enable_local_tools=False))
    client = TestClient(app)

    res = client.get("/curriculum/sudan/primary")
    assert res.status_code == 200
    data = res.json()
    assert data["total_grades"] == 9
    assert data["total_subjects"] >= 70
    assert data["total_items"] >= 400
    assert len(data["grades"]) == 9

    grade_nums = [g["grade"] for g in data["grades"]]
    assert grade_nums == [1, 2, 3, 4, 5, 6, 7, 8, 9]

    for g in data["grades"]:
        for s in g["subjects"]:
            for it in s["items"]:
                assert it["id"]
                assert it["title"]
                assert it.get("stage", "primary") == "primary"
                assert "ثانوي" not in it["title"]
                assert "الشهادة الثانوية" not in it["title"]
                assert it["kind"] in {"book", "solution", "exam", "summary"}
                assert it["download_url"].startswith("https://")
                assert "local_rel_path" not in it

    # Secondary endpoint returns Grades 10-14 cleanly without Primary/Basic contamination
    res_sec = client.get("/curriculum/sudan/secondary")
    assert res_sec.status_code == 200
    sec_data = res_sec.json()
    assert sec_data["total_grades"] == 5
    assert [g["grade"] for g in sec_data["grades"]] == [10, 11, 12, 13, 14]
    assert sec_data["total_items"] >= 200
    for g in sec_data["grades"]:
        for s in g["subjects"]:
            for it in s["items"]:
                assert it.get("stage") == "secondary"
                assert "ابتدائي" not in it["title"]
                assert "المتوسط" not in it["title"]
                assert "local_rel_path" not in it

    # Unified endpoint returns both separated stages cleanly
    res_all = client.get("/curriculum/sudan/catalog", params={"stage": "all"})
    assert res_all.status_code == 200
    all_data = res_all.json()
    assert len(all_data["grades"]) == 9
    assert len(all_data["secondary_grades"]) == 5

    # Filter by grade=1 and grade=8
    res_g1 = client.get("/curriculum/sudan/primary", params={"grade": 1})
    assert res_g1.status_code == 200
    assert res_g1.json()["total_grades"] == 1
    assert res_g1.json()["grades"][0]["grade"] == 1

    res_g8 = client.get("/curriculum/sudan/primary", params={"grade": 8})
    assert res_g8.status_code == 200
    assert res_g8.json()["grades"][0]["grade"] == 8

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
    def _first_rag_item(catalog: dict) -> dict | None:
        for g in catalog["grades"]:
            for s in g["subjects"]:
                for it in s["items"]:
                    if it.get("has_rag"):
                        return it
        return None

    primary_item = _first_rag_item(get_sudan_primary_catalog())
    secondary_item = _first_rag_item(get_sudan_secondary_catalog())
    assert primary_item is not None, "Expected RAG-indexed primary curriculum item"
    assert secondary_item is not None, "Expected RAG-indexed secondary curriculum item"

    app = main_module.create_app(replace(config.settings, enable_local_tools=False))
    client = TestClient(app)

    for target_item, query in [
        (primary_item, "اللغة العربية رياضيات علوم"),
        (secondary_item, "فيزياء كيمياء رياضيات اللغة العربية"),
    ]:
        meta, chunks, context = rag_store.retrieve_rag_context(
            user_id="test-user",
            doc_id=target_item["rag_doc_id"],
            query=query,
            top_k=4,
        )
        assert meta is not None
        assert len(chunks) >= 1
        assert len(context) >= 20

        item_res = client.get(f"/curriculum/sudan/items/{target_item['id']}")
        assert item_res.status_code == 200
        assert item_res.json()["item"]["id"] == target_item["id"]
        assert len(item_res.json()["excerpts"]) >= 1

    missing = client.get("/curriculum/sudan/primary/items/does_not_exist_123")
    assert missing.status_code == 404
