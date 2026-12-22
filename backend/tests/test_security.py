"""Security guards from the STRIDE review (docs/architecture/security-architecture.md)."""

from __future__ import annotations

import io

import numpy as np
import pytest
from PIL import Image

from ceraflaw import app as app_module
from ceraflaw.app import AuthThrottle, _host_allowed, create_app, decode_image_bytes
from ceraflaw.config import Config
from tests.test_app import FakeWorker


def make_client(db, **config):
    app = create_app(Config(**config), worker=FakeWorker(), db=db, predictor=lambda _f: [])
    app.testing = True
    return app.test_client()


# --- API key on every route ---------------------------------------------------------


@pytest.mark.parametrize("path", ["/", "/get_counts"])
def test_legacy_routes_need_the_api_key(db, path):
    client = make_client(db, api_key="s3cret")
    assert client.get(path).status_code == 401
    assert client.get(path, headers={"X-API-Key": "s3cret"}).status_code != 401


def test_legacy_start_cannot_bypass_the_key(db):
    worker = FakeWorker()
    app = create_app(Config(api_key="s3cret"), worker=worker, db=db, predictor=lambda _f: [])
    app.test_client().get("/")
    assert worker.running is False


def test_non_ascii_api_key_is_401_not_500(db):
    client = make_client(db, api_key="s3cret")
    # http headers are latin-1; a str with non-ASCII made hmac.compare_digest raise
    r = client.get("/api/history", headers={"X-API-Key": "s3crét"})
    assert r.status_code == 401
    assert r.json["error"].startswith("API key required")


def test_non_ascii_configured_key_matches_utf8_on_the_wire(db):
    client = make_client(db, api_key="clé")
    # WSGI servers hand over header bytes as latin-1 text: UTF-8 "clé" arrives as "clÃ©"
    wire = "clé".encode().decode("latin-1")
    assert client.get("/api/history", headers={"X-API-Key": wire}).status_code == 200
    assert client.get("/api/history", headers={"X-API-Key": "cle"}).status_code == 401


# --- brute-force throttle -----------------------------------------------------------


def test_wrong_keys_lock_out_the_client_with_429(db):
    client = make_client(db, api_key="s3cret")
    for i in range(app_module.MAX_AUTH_FAILURES):
        r = client.get("/api/history", headers={"X-API-Key": f"guess-{i}"})
        assert r.status_code == 401
    r = client.get("/api/history", headers={"X-API-Key": "s3cret"})
    assert r.status_code == 429  # locked out even with the right key until the window passes
    assert int(r.headers["Retry-After"]) >= 1
    # health stays open so monitoring and the app's connection check keep working
    assert client.get("/api/health").status_code == 200


def test_lockout_is_per_client_address(db):
    client = make_client(db, api_key="s3cret")
    attacker = {"REMOTE_ADDR": "10.0.0.66"}
    for i in range(app_module.MAX_AUTH_FAILURES):
        client.get("/api/history", headers={"X-API-Key": f"guess-{i}"}, environ_base=attacker)
    assert client.get("/api/history", environ_base=attacker).status_code == 429
    operator = {"REMOTE_ADDR": "10.0.0.5"}
    r = client.get("/api/history", headers={"X-API-Key": "s3cret"}, environ_base=operator)
    assert r.status_code == 200


def test_throttle_window_expires():
    now = [0.0]
    throttle = AuthThrottle(max_failures=3, window=60, clock=lambda: now[0])
    for key in (b"k1", b"k2", b"k3"):
        throttle.failed("a", key)
    assert throttle.retry_after("a") == 61
    now[0] = 30
    assert 1 <= throttle.retry_after("a") <= 31
    now[0] = 60
    assert throttle.retry_after("a") == 0
    assert "a" not in throttle._failures  # forgotten, no unbounded growth


def test_a_stale_key_repeated_does_not_lock_anyone_out(db):
    # one tablet polling every second with an old key, behind the same NAT as everyone
    client = make_client(db, api_key="s3cret")
    for _ in range(app_module.MAX_AUTH_FAILURES * 3):
        assert client.get("/api/history", headers={"X-API-Key": "old-key"}).status_code == 401
    assert client.get("/api/history", headers={"X-API-Key": "s3cret"}).status_code == 200


def test_a_missing_key_is_401_but_not_counted(db):
    client = make_client(db, api_key="s3cret")
    for _ in range(app_module.MAX_AUTH_FAILURES * 3):
        assert client.get("/api/history").status_code == 401
    assert client.get("/api/history", headers={"X-API-Key": "s3cret"}).status_code == 200


def test_throttle_tracks_a_bounded_number_of_clients():
    throttle = AuthThrottle(max_failures=2, window=60, clock=lambda: 0.0, max_clients=3)
    for n in range(10):
        throttle.failed(f"10.0.0.{n}", b"guess")
    assert list(throttle._failures) == ["10.0.0.7", "10.0.0.8", "10.0.0.9"]


def test_no_throttle_without_an_api_key(db):
    client = make_client(db)
    for _ in range(app_module.MAX_AUTH_FAILURES + 2):
        assert client.get("/api/history", headers={"X-API-Key": "x"}).status_code == 200


# --- DNS rebinding ------------------------------------------------------------------


@pytest.mark.parametrize(
    "host",
    ["localhost", "localhost:5000", "127.0.0.1:5000", "[::1]:5000", "10.0.2.2:5000", "LOCALHOST"],
)
def test_loopback_names_and_ip_literals_are_allowed(host):
    assert _host_allowed(host)


@pytest.mark.parametrize("host", ["evil.example", "evil.example:5000", "localhost.evil.example"])
def test_domain_names_are_refused(host):
    assert not _host_allowed(host)


def test_rebound_host_is_403_on_a_loopback_bind(db):
    client = make_client(db)  # default host 127.0.0.1
    r = client.get("/api/history", headers={"Host": "attacker.example:5000"})
    assert r.status_code == 403
    assert r.json == {"error": "Host not allowed"}
    assert client.get("/api/history", headers={"Host": "127.0.0.1:5000"}).status_code == 200


def test_rebinding_is_blocked_on_a_docker_style_bind(db):
    # Docker binds 0.0.0.0 inside the container even when only the host's loopback is
    # published, so the bind address cannot decide whether to check Host
    client = make_client(db, host="0.0.0.0")
    assert client.get("/api/history", headers={"Host": "attacker.example"}).status_code == 403
    assert client.get("/api/history", headers={"Host": "192.168.1.20:5000"}).status_code == 200


def test_lan_host_names_must_be_listed(db):
    client = make_client(db, host="0.0.0.0", allowed_hosts="inspection-pc.local, QA-Station")
    for host in ("inspection-pc.local:5000", "qa-station"):
        assert client.get("/api/history", headers={"Host": host}).status_code == 200, host
    assert client.get("/api/history", headers={"Host": "other.local"}).status_code == 403


def test_allowed_hosts_star_turns_the_check_off(db):
    client = make_client(db, host="0.0.0.0", allowed_hosts="*")
    assert client.get("/api/history", headers={"Host": "anything.example"}).status_code == 200


def test_loopback_detection_covers_every_spelling():
    from ceraflaw.app import _is_loopback

    assert all(_is_loopback(h) for h in ("127.0.0.1", "127.0.0.2", "::1", "localhost"))
    assert not any(_is_loopback(h) for h in ("0.0.0.0", "192.168.1.20", "station.local"))


# --- CORS default -------------------------------------------------------------------


def _preflight(client, origin):
    return client.options(
        "/api/history",
        headers={"Origin": origin, "Access-Control-Request-Method": "GET"},
    )


@pytest.mark.parametrize(
    "origin", ["http://localhost:8080", "http://127.0.0.1:5173", "http://[::1]:3000"]
)
def test_default_cors_allows_local_pages(db, origin):
    r = _preflight(make_client(db), origin)
    assert r.headers.get("Access-Control-Allow-Origin") == origin


@pytest.mark.parametrize(
    "origin", ["https://evil.example", "http://localhost.evil.example", "null"]
)
def test_default_cors_refuses_other_sites(db, origin):
    r = _preflight(make_client(db), origin)
    assert "Access-Control-Allow-Origin" not in r.headers


def test_cors_star_is_still_available_when_asked_for(db):
    r = _preflight(make_client(db, cors_origins="*"), "https://anything.example")
    assert r.headers.get("Access-Control-Allow-Origin") in ("*", "https://anything.example")


def test_cors_allow_list(db):
    client = make_client(db, cors_origins="https://hmi.factory.lan, https://qa.factory.lan")
    assert (
        _preflight(client, "https://qa.factory.lan").headers.get("Access-Control-Allow-Origin")
        == "https://qa.factory.lan"
    )
    assert "Access-Control-Allow-Origin" not in _preflight(client, "http://localhost:8080").headers


def test_default_cors_setting_is_local_only():
    assert Config().cors_origins == ""


# --- image decoding -----------------------------------------------------------------


def test_too_many_pixels_is_refused(monkeypatch):
    monkeypatch.setattr(app_module, "MAX_IMAGE_PIXELS", 100)
    buf = io.BytesIO()
    Image.new("RGB", (20, 20), "white").save(buf, "PNG")
    assert decode_image_bytes(buf.getvalue()) is None


def test_image_pillow_refuses_never_reaches_opencv(monkeypatch):
    def bomb(*_a, **_k):
        raise Image.DecompressionBombError("decompression bomb")

    def must_not_decode(*_a, **_k):
        raise AssertionError("OpenCV must not decode an image Pillow refused")

    monkeypatch.setattr(app_module.Image, "open", bomb)
    monkeypatch.setattr(app_module.cv2, "imdecode", must_not_decode)
    buf = io.BytesIO()
    Image.new("RGB", (4, 4)).save(buf, "PNG")
    assert decode_image_bytes(buf.getvalue()) is None


def test_unknown_format_still_falls_back_to_opencv(monkeypatch):
    calls = []

    def fake_imdecode(buf, flags):
        calls.append(len(buf))
        return np.zeros((8, 8, 3), dtype=np.uint8)

    monkeypatch.setattr(app_module.cv2, "imdecode", fake_imdecode)
    frame = decode_image_bytes(b"not-an-image-pillow-knows")
    assert calls and frame is not None and frame.shape == (8, 8, 3)
