import pytest

from ceraflaw.app import create_app
from ceraflaw.config import Config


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


def test_full_inspection_is_saved_to_history(client):
    r = client.post("/api/detection/start", json={"batch_id": "B1", "tile_size": "60x60"})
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


def test_double_start_and_idle_stop_are_conflicts(client):
    client.post("/api/detection/start", json={"batch_id": "B1", "tile_size": "60x60"})
    again = client.post("/api/detection/start", json={"batch_id": "B1", "tile_size": "60x60"})
    assert again.status_code == 409
    client.post("/api/detection/stop")
    assert client.post("/api/detection/stop").status_code == 409


def test_clear_history(client):
    client.post("/api/detection/start", json={"batch_id": "B1", "tile_size": "60x60"})
    client.post("/api/detection/stop")
    assert client.delete("/api/history").status_code == 204
    assert client.get("/api/history").json == []


def test_start_failure_returns_500(client, worker):
    def boom():
        raise OSError("model missing")

    worker.start = boom
    r = client.post("/api/detection/start", json={"batch_id": "B1", "tile_size": "60x60"})
    assert r.status_code == 500
    assert "model missing" in r.json["error"]


def test_legacy_routes_still_work(client):
    assert client.post("/", data={"start": "true"}).status_code == 200
    assert client.get("/get_counts").status_code == 200
    assert client.get("/?stop=true").status_code == 200
    assert client.get("/?stop=true").status_code == 409


def test_stop_saves_run_when_video_already_ended(client, worker):
    client.post("/api/detection/start", json={"batch_id": "B2", "tile_size": "30x30"})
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
