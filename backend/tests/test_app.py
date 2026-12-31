import pytest

from ceraflaw.app import create_app
from ceraflaw.config import Config
from tests.conftest import tile_jpeg_b64


class FakeWorker:
    def __init__(self):
        self.running = False
        self.error = None
        self.latest_jpeg = None
        self.counts = {"edge_chipping_count": 0, "surface_defect_count": 0, "line_crack_count": 0}

    def start(self):
        if self.running:
            raise RuntimeError("already running")
        self.running = True

    def stop(self):
        self.running = False
        self.counts = {"edge_chipping_count": 3, "surface_defect_count": 1, "line_crack_count": 2}
        return self.counts


@pytest.fixture
def worker():
    return FakeWorker()


@pytest.fixture
def client(worker, db):
    app = create_app(Config(), worker=worker, db=db)
    app.testing = True
    return app.test_client()


def test_health(client):
    assert client.get("/api/health").json["status"] == "ok"
    # AGPL section 13: every network user can find the source, even without a key
    assert client.get("/api/health").json["license"] == "AGPL-3.0-only"
    assert client.get("/api/health").json["source_url"].startswith("https://")


def test_full_inspection_is_saved_to_history(client):
    r = client.post(
        "/api/detection/start",
        json={"batch_id": "B1", "tile_size": "60x60", "operator": "Nimal"},
    )
    assert r.status_code == 201
    assert client.get("/api/detection/status").json["running"] is True

    r = client.post("/api/detection/stop")
    assert r.status_code == 200
    assert r.json["counts"]["edge_chipping_count"] == 3

    [row] = client.get("/api/history").json
    assert row["batch_id"] == "B1"
    assert row["line_crack_count"] == 2


def test_start_requires_batch_and_tile(client):
    assert client.post("/api/detection/start", json={"batch_id": "B1"}).status_code == 400
    assert (
        client.post(
            "/api/detection/start", json={"batch_id": "B1", "tile_size": "60x60"}
        ).status_code
        == 400
    )


def test_double_start_and_idle_stop_are_conflicts(client):
    body = {"batch_id": "B1", "tile_size": "60x60", "operator": "Nimal"}
    client.post("/api/detection/start", json=body)
    again = client.post("/api/detection/start", json=body)
    assert again.status_code == 409
    client.post("/api/detection/stop")
    assert client.post("/api/detection/stop").status_code == 409


def test_clear_history_requires_allow_purge(worker, db):
    app = create_app(Config(), worker=worker, db=db)
    client = app.test_client()
    client.post(
        "/api/detection/start",
        json={"batch_id": "B1", "tile_size": "60x60", "operator": "Nimal"},
    )
    client.post("/api/detection/stop")
    assert client.delete("/api/history").status_code == 403
    assert len(client.get("/api/history").json) == 1

    purge_client = create_app(Config(allow_purge=True), worker=worker, db=db).test_client()
    r = purge_client.delete("/api/history")
    assert r.status_code == 200
    assert r.json["deleted"] == 1 and r.json["exported"]
    assert purge_client.get("/api/history").json == []


def test_start_failure_returns_500(client, worker):
    def boom():
        raise OSError("model missing")

    worker.start = boom
    r = client.post(
        "/api/detection/start",
        json={"batch_id": "B1", "tile_size": "60x60", "operator": "Nimal"},
    )
    assert r.status_code == 500
    assert "model missing" in r.json["error"]


def test_legacy_routes_still_work(client):
    assert client.post("/", data={"start": "true"}).status_code == 200
    assert client.get("/get_counts").status_code == 200
    assert client.get("/?stop=true").status_code == 200
    assert client.get("/?stop=true").status_code == 409


def test_stop_saves_run_when_video_already_ended(client, worker):
    client.post(
        "/api/detection/start",
        json={"batch_id": "B2", "tile_size": "30x30", "operator": "Nimal"},
    )
    worker.running = False  # source ended by itself
    worker.counts = {"edge_chipping_count": 0, "surface_defect_count": 4, "line_crack_count": 0}
    r = client.post("/api/detection/stop")
    assert r.status_code == 200
    [row] = client.get("/api/history").json
    assert row["surface_defect_count"] == 4
    assert row["ended_at"] is not None


def test_latest_frame(client, worker):
    assert client.get("/api/detection/frame").status_code == 404
    worker.latest_jpeg = b"\xff\xd8jpeg"
    r = client.get("/api/detection/frame")
    assert r.status_code == 200
    assert r.mimetype == "image/jpeg"


def test_stop_stores_line_run_verdict(client, db):
    client.post(
        "/api/detection/start",
        json={"batch_id": "B1", "tile_size": "60x60", "operator": "Nimal"},
    )
    r = client.post("/api/detection/stop")
    assert r.json["verdict"] == "FAIL"  # 6 counted defects >= CERAFLAW_RUN_FAIL_DEFECTS (5)
    [row] = db.list_inspections()
    assert (row["status"], row["ai_verdict"], row["rule_version"]) == (
        "completed",
        "FAIL",
        "2026.12-2",
    )
    assert row["review_conf"] == 0.4 and row["fail_conf"] == 0.6
    assert row["model_name"] == "model_n.pt"


def test_live_status_raises_alert_at_run_fail_threshold(client, worker):
    client.post(
        "/api/detection/start",
        json={"batch_id": "B1", "tile_size": "60x60", "operator": "Nimal"},
    )
    status = client.get("/api/detection/status").json
    assert status["live_verdict"] == "PASS" and status["alert"] is False
    worker.counts = {"edge_chipping_count": 1, "surface_defect_count": 0, "line_crack_count": 0}
    assert client.get("/api/detection/status").json["live_verdict"] == "REVIEW"
    worker.counts = {"edge_chipping_count": 5, "surface_defect_count": 0, "line_crack_count": 0}
    status = client.get("/api/detection/status").json
    assert status["alert"] is True and status["run_fail_defects"] == 5


def test_run_with_worker_error_is_incomplete(client, worker, db):
    client.post(
        "/api/detection/start",
        json={"batch_id": "B3", "tile_size": "60x60", "operator": "Nimal"},
    )
    worker.running = False
    worker.error = "camera lost"
    r = client.post("/api/detection/stop")
    assert r.json["verdict"] == "INCOMPLETE"
    [row] = db.list_inspections()
    assert row["status"] == "incomplete" and row["ai_verdict"] is None


def test_thresholds_get_put_reset_and_persist(worker, db):
    app = create_app(Config(), worker=worker, db=db)
    client = app.test_client()
    th = client.get("/api/settings/thresholds").json
    assert (th["detection"], th["review"], th["fail"], th["run_fail_defects"]) == (
        0.25,
        0.4,
        0.6,
        5,
    )
    assert th["customised"] is False

    r = client.put("/api/settings/thresholds", json={"fail": 0.7, "run_fail_defects": 3})
    assert r.status_code == 200
    assert r.json["fail"] == 0.7 and r.json["customised"] is True

    # a restart keeps the saved values
    again = create_app(Config(), worker=worker, db=db).test_client()
    assert again.get("/api/settings/thresholds").json["run_fail_defects"] == 3

    r = client.delete("/api/settings/thresholds")
    assert r.json["fail"] == 0.6 and r.json["customised"] is False


@pytest.mark.parametrize(
    "body", [{"review": 0.9}, {"fail": "high"}, {"nope": 1}, {}, ["review", 0.5]]
)
def test_invalid_thresholds_are_400(client, body):
    r = client.put("/api/settings/thresholds", json=body)
    assert r.status_code == 400
    assert "error" in r.json


def test_thresholds_locked_while_running(client):
    client.post(
        "/api/detection/start",
        json={"batch_id": "B1", "tile_size": "60x60", "operator": "Nimal"},
    )
    assert client.put("/api/settings/thresholds", json={"fail": 0.7}).status_code == 409
    assert client.delete("/api/settings/thresholds").status_code == 409


def test_new_thresholds_apply_to_spot_checks(db):
    app = create_app(Config(), db=db, predictor=lambda _f: [(10, 10, 60, 60, 0.65, 0)])
    client = app.test_client()
    img = "data:image/jpeg;base64," + tile_jpeg_b64()
    req = {"image_base64": img, "operator": "Nimal"}
    assert client.post("/api/inspect/image", json=req).json["verdict"] == "FAIL"
    client.put("/api/settings/thresholds", json={"fail": 0.7})
    body = client.post("/api/inspect/image", json=req).json
    assert body["verdict"] == "REVIEW"
    assert body["thresholds"]["fail"] == 0.7
    assert body["rule_version"] == "2026.12-2"
    row = db.get_inspection(body["inspection_id"])
    assert row["fail_conf"] == 0.7 and row["ai_verdict"] == "REVIEW"


def test_resolve_review_flow(client, db):
    iid = db.record_spot_check("S1", "60x60", {}, "REVIEW")
    url = f"/api/inspections/{iid}/resolve"
    assert client.post(url, json={"verdict": "FAIL", "reason": "chip"}).status_code == 400
    assert (
        client.post(url, json={"verdict": "MAYBE", "reason": "x", "resolved_by": "A"}).status_code
        == 400
    )
    r = client.post(url, json={"verdict": "pass", "reason": "glaze vein", "resolved_by": "Ana"})
    assert r.status_code == 200
    assert r.json["final_verdict"] == "PASS" and r.json["ai_verdict"] == "REVIEW"
    again = client.post(url, json={"verdict": "FAIL", "reason": "x", "resolved_by": "A"})
    assert again.status_code == 409
    missing = client.post("/api/inspections/999/resolve", json={"verdict": "PASS"})
    assert missing.status_code in (400, 404)
    ok = {"verdict": "PASS", "reason": "x", "resolved_by": "A"}
    assert client.post("/api/inspections/999/resolve", json=ok).status_code == 404
    assert client.get(f"/api/inspections/{iid}").json["resolved_by"] == "Ana"
    assert client.get("/api/inspections/999").status_code == 404


def test_history_filters_and_validation(client, db):
    db.record_spot_check("S1", "60x60", {}, "REVIEW")
    db.record_spot_check("S2", "60x60", {}, "PASS")
    assert [r["batch_id"] for r in client.get("/api/history?verdict=REVIEW").json] == ["S1"]
    assert [r["batch_id"] for r in client.get("/api/history?batch_id=S2").json] == ["S2"]
    assert len(client.get("/api/history?limit=1&offset=1").json) == 1
    assert client.get("/api/history?verdict=MAYBE").status_code == 400
    assert client.get("/api/history?status=paused").status_code == 400
    assert client.get("/api/history?limit=0").status_code == 400
    assert client.get("/api/history?limit=abc").status_code == 400


def test_oversized_upload_is_413_json(db):
    cfg = Config(max_upload_mb=1)
    client = create_app(cfg, worker=FakeWorker(), db=db, predictor=lambda _f: []).test_client()
    r = client.post("/api/inspect/image", json={"image_base64": "A" * (2 * 1024 * 1024)})
    assert r.status_code == 413
    assert "1 MB" in r.json["error"]


def test_decode_image_bytes_rejects_oversized_payload():
    from ceraflaw.app import decode_image_bytes

    oversized = b"\x00" * (21 * 1024 * 1024)
    assert decode_image_bytes(oversized) is None


def test_model_select_rejects_path_traversal(tmp_path):
    models_dir = tmp_path / "models"
    models_dir.mkdir()
    (models_dir / "model_n.pt").write_bytes(b"n")
    cfg = Config(model_path=models_dir / "model_n.pt", db_path=tmp_path / "t.db")
    from ceraflaw.db import Database

    db = Database(tmp_path / "t.db")
    client = create_app(cfg, db=db).test_client()
    for bad in ("../../etc/passwd", "/etc/passwd", "subdir/model.pt", "..\\x.pt"):
        r = client.post("/api/models/select", json={"model": bad})
        assert r.status_code in (400, 404), (bad, r.status_code)
    # active model unchanged
    assert client.get("/api/models").json["active_model"] == "model_n.pt"


def test_preflight_options_allowed_with_api_key(db):
    cfg = Config(api_key="s3cret", cors_origins="http://localhost:3000")
    client = create_app(cfg, worker=FakeWorker(), db=db, predictor=lambda _f: []).test_client()
    r = client.options(
        "/api/history",
        headers={
            "Origin": "http://localhost:3000",
            "Access-Control-Request-Method": "GET",
            "Access-Control-Request-Headers": "X-API-Key",
        },
    )
    assert r.status_code in (200, 204)
    assert r.headers.get("Access-Control-Allow-Origin") == "http://localhost:3000"


def test_unknown_route_and_method_return_json(client):
    r = client.get("/api/nope")
    assert r.status_code == 404 and "error" in r.json
    r = client.put("/api/health")
    assert r.status_code == 405 and "error" in r.json


def test_concurrent_starts_create_one_run(worker, db):
    import threading
    import time as _time

    def slow_start():
        _time.sleep(0.05)
        FakeWorker.start(worker)

    worker.start = slow_start
    app = create_app(Config(), worker=worker, db=db)
    codes = []

    def go():
        with app.test_client() as c:
            codes.append(
                c.post(
                    "/api/detection/start",
                    json={"batch_id": "B", "tile_size": "1", "operator": "Nimal"},
                ).status_code
            )

    threads = [threading.Thread(target=go) for _ in range(4)]
    for t in threads:
        t.start()
    for t in threads:
        t.join()
    assert sorted(codes) == [201, 409, 409, 409]
    assert len(db.list_inspections()) == 1


def test_live_view_clients_are_capped_and_slots_are_released(monkeypatch, db):
    import ceraflaw.app as app_module

    monkeypatch.setattr(app_module, "MAX_STREAM_CLIENTS", 1)
    worker = FakeWorker()
    worker.running = True
    worker.latest_jpeg = b"\xff\xd8jpeg\xff\xd9"
    client = create_app(Config(), worker=worker, db=db).test_client()

    first = client.get("/api/detection/stream")
    assert first.status_code == 200
    busy = client.get("/api/detection/stream")
    assert busy.status_code == 503 and "/api/detection/frame" in busy.json["error"]

    # the viewer disconnects before any frame was sent: its slot must come back
    first.close()
    second = client.get("/api/detection/stream")
    assert second.status_code == 200
    second.close()
