"""Tests for configurable alert rules, alert generation, hysteresis, and inbox API."""

from __future__ import annotations

import pytest

from ceraflaw.alerts import AlertRules
from ceraflaw.app import create_app
from ceraflaw.config import Config
from ceraflaw.detector import DefectCounter
from ceraflaw.worker import DetectionWorker

from .conftest import CLASSES, ScriptedPredictor, tile_jpeg_b64


def _make_app(tmp_path, frames_by_call=None):
    db_path = tmp_path / "ceraflaw.db"
    frames_by_call = frames_by_call or []

    def predict(frame):
        return frames_by_call.pop(0) if frames_by_call else []

    worker = DetectionWorker(
        lambda: DefectCounter(predict=predict, class_names=CLASSES),
        source=0,
    )
    app = create_app(
        Config(db_path=db_path, camera_source="0"),
        worker=worker,
        predictor=predict,
    )
    app.config["TESTING"] = True
    return app, db_path


def test_alert_rules_validation_and_update():
    rules = AlertRules().validate()
    assert rules.batch_fail_rate_pct == 20.0
    updated = rules.updated(
        {"batch_fail_rate_pct": 10, "batch_min_records": 3, "crack_alert": False}
    )
    assert updated.batch_fail_rate_pct == 10.0
    assert updated.batch_min_records == 3
    assert updated.crack_alert is False

    for bad in [
        {"batch_fail_rate_pct": 0},
        {"batch_fail_rate_pct": 101},
        {"batch_fail_rate_pct": True},
        {"batch_min_records": 0},
        {"batch_min_records": 1.5},
        {"line_defect_limit": 0},
        {"enabled": "yes"},
        {"unknown_key": 1},
    ]:
        with pytest.raises(ValueError):
            rules.updated(bad)


def test_alert_settings_get_put_reset_and_persist(tmp_path):
    app, db_path = _make_app(tmp_path)
    client = app.test_client()

    res = client.get("/api/settings/alerts")
    assert res.status_code == 200
    assert res.json["customised"] is False
    assert res.json["batch_fail_rate_pct"] == 20.0

    res = client.put(
        "/api/settings/alerts",
        json={"batch_fail_rate_pct": 25.0, "batch_min_records": 2},
    )
    assert res.status_code == 200
    assert res.json["customised"] is True
    assert res.json["batch_fail_rate_pct"] == 25.0
    assert res.json["batch_min_records"] == 2

    # persisted across app restart
    app2 = create_app(Config(db_path=db_path), predictor=lambda _: [])
    res2 = app2.test_client().get("/api/settings/alerts")
    assert res2.json["batch_fail_rate_pct"] == 25.0
    assert res2.json["customised"] is True

    # invalid update -> 400
    assert client.put("/api/settings/alerts", json={"batch_fail_rate_pct": 0}).status_code == 400
    assert client.put("/api/settings/alerts", json={}).status_code == 400

    # reset -> back to defaults
    reset = client.delete("/api/settings/alerts")
    assert reset.status_code == 200
    assert reset.json["customised"] is False
    assert reset.json["batch_fail_rate_pct"] == 20.0


def test_batch_fail_rate_alert_fires_once_and_recovers(tmp_path):
    # 1st spot-check: FAIL (high-conf edge chipping), 2nd: PASS, 3rd: PASS, 4th: PASS
    frames = [
        [(10, 10, 50, 50, 0.90, 0)],
        [],
        [],
        [],
    ]
    app, _ = _make_app(tmp_path, frames)
    client = app.test_client()
    client.put(
        "/api/settings/alerts",
        json={"batch_fail_rate_pct": 40.0, "batch_min_records": 2, "crack_alert": False},
    )
    img = tile_jpeg_b64()

    # 1st FAIL: only 1 decided record (< batch_min_records=2) -> no alert yet
    r1 = client.post(
        "/api/inspect/image",
        json={"image_base64": img, "batch_id": "B-RATE-1", "operator": "Nimal"},
    )
    assert r1.status_code == 200 and r1.json["verdict"] == "FAIL"
    assert client.get("/api/alerts").json["alerts"] == []

    # 2nd PASS: 1/2 = 50% >= 40% -> batch_fail_rate alert opens
    r2 = client.post(
        "/api/inspect/image",
        json={"image_base64": img, "batch_id": "B-RATE-1", "operator": "Nimal"},
    )
    assert r2.status_code == 200 and r2.json["verdict"] == "PASS"
    alerts = client.get("/api/alerts").json
    assert len(alerts["alerts"]) == 1
    assert alerts["unacknowledged_count"] == 1
    alert = alerts["alerts"][0]
    assert alert["rule"] == "batch_fail_rate"
    assert alert["severity"] == "critical"
    assert alert["batch_id"] == "B-RATE-1"
    assert alert["resolved_at"] is None

    # 3rd PASS: 1/3 = 33.3% < 40% -> alert recovers (resolved_at set)
    r3 = client.post(
        "/api/inspect/image",
        json={"image_base64": img, "batch_id": "B-RATE-1", "operator": "Nimal"},
    )
    assert r3.status_code == 200 and r3.json["verdict"] == "PASS"
    resolved = client.get("/api/alerts?resolved=true").json["alerts"]
    assert len(resolved) == 1
    assert resolved[0]["resolved_at"] is not None
    assert client.get("/api/alerts?resolved=false").json["alerts"] == []


def test_crack_alert_and_acknowledge_flow(tmp_path):
    frames = [[(10, 10, 50, 50, 0.35, 2)]]  # line_crack -> REVIEW + crack_detected alert
    app, _ = _make_app(tmp_path, frames)
    client = app.test_client()
    img = tile_jpeg_b64()

    res = client.post(
        "/api/inspect/image",
        json={"image_base64": img, "batch_id": "B-CRACK", "operator": "Nimal"},
    )
    assert res.status_code == 200 and res.json["verdict"] == "REVIEW"

    inbox = client.get("/api/alerts?acknowledged=false").json
    assert inbox["unacknowledged_count"] == 1
    alert_id = inbox["alerts"][0]["id"]
    assert inbox["alerts"][0]["rule"] == "crack_detected"
    assert inbox["alerts"][0]["severity"] == "warning"

    # missing acknowledged_by -> 400
    assert client.post(f"/api/alerts/{alert_id}/acknowledge", json={}).status_code == 400
    # unknown alert -> 404
    assert (
        client.post("/api/alerts/9999/acknowledge", json={"acknowledged_by": "Ana"}).status_code
        == 404
    )

    ack = client.post(
        f"/api/alerts/{alert_id}/acknowledge",
        json={"acknowledged_by": "Ana", "comment": "Inspected kiln zone 2"},
    )
    assert ack.status_code == 200
    assert ack.json["acknowledged_by"] == "Ana"
    assert ack.json["ack_comment"] == "Inspected kiln zone 2"
    assert ack.json["acknowledged_at"] is not None

    # double acknowledge -> 409
    assert (
        client.post(
            f"/api/alerts/{alert_id}/acknowledge", json={"acknowledged_by": "Ana"}
        ).status_code
        == 409
    )
    assert client.get("/api/alerts").json["unacknowledged_count"] == 0


def test_demo_inspections_do_not_trigger_alerts(tmp_path):
    frames = [[(10, 10, 50, 50, 0.90, 2)]]
    app, _ = _make_app(tmp_path, frames)
    client = app.test_client()
    img = tile_jpeg_b64()

    res = client.post(
        "/api/inspect/image",
        json={"image_base64": img, "batch_id": "B-DEMO", "operator": "Nimal", "is_demo": True},
    )
    assert res.status_code == 200
    assert client.get("/api/alerts").json["alerts"] == []


def test_worker_wait_for_frame_and_empty_frame_guard(tmp_path):
    from .conftest import DATA

    worker = DetectionWorker(
        lambda: DefectCounter(predict=ScriptedPredictor([]), class_names=CLASSES),
        source=str(DATA / "sample.mp4"),
    )
    worker.start()
    fid, jpeg = worker.wait_for_frame(-1, timeout=2.0)
    assert fid >= 1
    assert jpeg is not None
    if worker.running:
        worker.stop()

    # Empty frame raises ValueError in DefectCounter
    counter = DefectCounter(predict=ScriptedPredictor([]), class_names=CLASSES)
    with pytest.raises(ValueError, match="empty"):
        counter.process_frame(None)  # type: ignore[arg-type]


def test_history_export_rejects_invalid_verdict(tmp_path):
    app, _ = _make_app(tmp_path)
    res = app.test_client().get("/api/history/export?verdict=BOGUS")
    assert res.status_code == 400
