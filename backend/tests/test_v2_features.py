"""Tests for CeraFlaw v2 backend endpoints: spot-check, analytics, models, and export."""

from __future__ import annotations

import base64
from pathlib import Path

import numpy as np

from ceraflaw.app import create_app
from ceraflaw.config import Config
from ceraflaw.db import Database
from ceraflaw.detector import inspect_image


def _dummy_jpeg_bytes() -> bytes:
    from tests.conftest import tile_jpeg_bytes

    return tile_jpeg_bytes()


def test_inspect_image_pass_and_fail_verdicts():
    img = np.zeros((200, 200, 3), dtype=np.uint8)
    classes = ["edge-chipping", "surface-defect", "line/crack"]

    _, clean_report = inspect_image(img, lambda _: [], classes)
    assert clean_report["verdict"] == "PASS"
    assert clean_report["total_defects"] == 0

    # ADR 0010: a crack below fail_conf is REVIEW, not FAIL
    _, crack_report = inspect_image(img, lambda _: [(10, 10, 80, 80, 0.45, 2)], classes)
    assert crack_report["verdict"] == "REVIEW"
    assert crack_report["counts"]["line_crack_count"] == 1
    assert crack_report["detections"][0]["severity"] == "medium"

    _, crack_fail = inspect_image(img, lambda _: [(10, 10, 80, 80, 0.61, 2)], classes)
    assert crack_fail["verdict"] == "FAIL"
    assert crack_fail["detections"][0]["severity"] == "high"

    _, review_report = inspect_image(img, lambda _: [(10, 10, 50, 50, 0.45, 1)], classes)
    assert review_report["verdict"] == "REVIEW"
    assert review_report["counts"]["surface_defect_count"] == 1

    # non-crack detections below review_conf are evidence only
    _, low_report = inspect_image(img, lambda _: [(10, 10, 50, 50, 0.35, 1)], classes)
    assert low_report["verdict"] == "PASS"
    assert low_report["counts"]["surface_defect_count"] == 1


def test_spot_check_endpoint_and_analytics_and_csv(tmp_path: Path):
    db = Database(tmp_path / "test.db")
    cfg = Config(db_path=tmp_path / "test.db")

    def fake_predict(_frame):
        return [(20.0, 20.0, 90.0, 90.0, 0.82, 0)]

    app = create_app(config=cfg, db=db, predictor=fake_predict)
    client = app.test_client()

    b64 = base64.b64encode(_dummy_jpeg_bytes()).decode("ascii")
    res = client.post(
        "/api/inspect/image",
        json={
            "image_base64": b64,
            "batch_id": "SPOT-42",
            "tile_size": "60x60",
            "operator": "Nimal",
        },
    )
    assert res.status_code == 200
    body = res.get_json()
    assert body["verdict"] == "FAIL"
    assert body["counts"]["edge_chipping_count"] == 1
    assert body["batch_id"] == "SPOT-42"
    assert len(body["annotated_image_base64"]) > 100

    summary_res = client.get("/api/analytics/summary")
    assert summary_res.status_code == 200
    summary = summary_res.get_json()
    assert summary["total_inspections"] == 1
    assert summary["total_defects"] == 1
    assert summary["fail_count"] == 1
    assert summary["top_defect"] == "edge_chipping"

    csv_res = client.get("/api/history/export")
    assert csv_res.status_code == 200
    assert "text/csv" in csv_res.content_type
    csv_text = csv_res.get_data(as_text=True)
    assert "SPOT-42" in csv_text
    assert "spot_check" in csv_text


def test_models_list_and_select(tmp_path: Path):
    models_dir = tmp_path / "models"
    models_dir.mkdir()
    (models_dir / "model_n.pt").write_bytes(b"n")
    (models_dir / "model_s.pt").write_bytes(b"ss")
    cfg = Config(model_path=models_dir / "model_n.pt", db_path=tmp_path / "test.db")
    app = create_app(config=cfg, db=Database(tmp_path / "test.db"))
    client = app.test_client()

    res = client.get("/api/models")
    assert res.status_code == 200
    data = res.get_json()
    assert data["active_model"] == "model_n.pt"
    assert len(data["models"]) == 2

    sel = client.post("/api/models/select", json={"model": "model_s.pt"})
    assert sel.status_code == 200
    assert sel.get_json()["active_model"] == "model_s.pt"

    missing = client.post("/api/models/select", json={"model": "nonexistent.pt"})
    assert missing.status_code == 404
