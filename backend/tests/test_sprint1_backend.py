"""Sprint 1 Must stories: CF-2502, CF-2504 to CF-2509 and rules V15 to V25."""

from __future__ import annotations

import base64
import io
from datetime import UTC, datetime, timedelta

import cv2
import numpy as np
import pytest
from PIL import Image

from ceraflaw.app import create_app, decode_image_bytes
from ceraflaw.batches import normalize_batch_id, validate_batch_id
from ceraflaw.config import Config
from ceraflaw.db import Database
from ceraflaw.detector import DefectCounter
from ceraflaw.quality import MIN_BLUR, assess_photo
from ceraflaw.shifts import (
    DEFAULT_SHIFTS,
    parse_shifts,
    previous_shift,
    resolve_shift,
    shift_window,
)
from ceraflaw.verdict import (
    Thresholds,
    line_run_verdict,
    merge_overlaps,
    spot_check_verdict,
)
from ceraflaw.worker import DetectionWorker
from tests.conftest import CLASSES, ScriptedPredictor, tile_image, tile_jpeg_b64

ZERO = {"edge_chipping_count": 0, "surface_defect_count": 0, "line_crack_count": 0}


class FakeWorker:
    def __init__(self, frames_processed: int = 10):
        self.running = False
        self.error = None
        self.latest_jpeg = None
        self.frames_processed = frames_processed
        self.counts = dict(ZERO)

    def start(self):
        if self.running:
            raise RuntimeError("already running")
        self.running = True

    def stop(self):
        self.running = False
        return self.counts


@pytest.fixture
def worker():
    return FakeWorker()


@pytest.fixture
def client(worker, db):
    app = create_app(Config(), worker=worker, db=db, predictor=lambda _f: [])
    app.testing = True
    return app.test_client()


def _start(client, **overrides):
    body = {"batch_id": "B1", "tile_size": "60x60", "operator": "Nimal", **overrides}
    return client.post("/api/detection/start", json=body)


def _spot(client, image_b64: str | None = None, **extra):
    body = {
        "image_base64": image_b64 or tile_jpeg_b64(),
        "batch_id": "SPOT-1",
        "tile_size": "60x60",
        "operator": "Nimal",
        **extra,
    }
    return client.post("/api/inspect/image", json=body)


def _b64(frame: np.ndarray) -> str:
    ok, buf = cv2.imencode(".jpg", frame, [cv2.IMWRITE_JPEG_QUALITY, 95])
    assert ok
    return base64.b64encode(buf.tobytes()).decode("ascii")


# ---- CF-2502: photo quality gate (V1, V6, V13, V22, V25) -------------------


def test_quality_gate_rejects_bad_photos_with_nothing_saved(client, db):
    two_tiles = np.full((480, 800, 3), 100, dtype=np.uint8)
    rng = np.random.default_rng(3)
    for x in (40, 460):
        noise = rng.integers(-40, 41, (380, 300, 3))
        two_tiles[50:430, x : x + 300] = np.clip(160 + noise, 0, 255).astype(np.uint8)
    blurred = cv2.GaussianBlur(tile_image(), (31, 31), 15)
    cases = {
        "dark": np.full((480, 640, 3), 5, dtype=np.uint8),
        "blurred": blurred,
        "small": cv2.resize(tile_image(), (200, 150)),
        "no tile": np.full((480, 640, 3), 128, dtype=np.uint8),
        "two tiles": two_tiles,
    }
    for name, frame in cases.items():
        res = _spot(client, _b64(frame))
        assert res.status_code == 200, name
        body = res.json
        assert body["verdict"] == "RETAKE", name
        assert body["inspection_id"] is None and body["saved"] is False, name
        assert body["reason"], name
    assert db.list_inspections(include_demo=True, include_deleted=True) == []


def _phone_tile_photo(seed: int = 11) -> np.ndarray:
    """A sharp phone photo of a plain matte tile: 1600x2133 like the app's camera
    upload, low-contrast mottling, sensor grain, a chip, and grout lines that run
    off the frame so no closed tile outline is visible."""
    width, height = 1600, 2133
    rng = np.random.default_rng(seed)
    mottle = cv2.GaussianBlur(rng.normal(0, 1, (height, width)), (0, 0), 25)
    mottle = mottle / (np.abs(mottle).max() + 1e-9) * 18
    gray = 150 + mottle + rng.normal(0, 5, (height, width))
    for y in (90, height - 110):
        gray[y : y + 10, :] = 55
    gray[:, width - 40 : width - 30] = 55
    cv2.circle(gray, (1150, 700), 22, 40, -1)
    gray = cv2.GaussianBlur(np.clip(gray, 0, 255).astype(np.uint8), (0, 0), 0.8)
    ok, buf = cv2.imencode(
        ".jpg", cv2.cvtColor(gray, cv2.COLOR_GRAY2BGR), [cv2.IMWRITE_JPEG_QUALITY, 90]
    )
    assert ok
    return cv2.imdecode(buf, cv2.IMREAD_COLOR)


def test_sharp_plain_tile_phone_photo_is_not_retake(client, db):
    """Regression: every real phone photo of a plain tile came back RETAKE
    ("blurred") because the blur limit was tuned on small, busy test images."""
    photo = _phone_tile_photo()
    quality = assess_photo(photo)
    assert quality.ok is True, quality.reason
    assert quality.tiles == 1
    assert quality.blur_score >= MIN_BLUR

    body = _spot(client, _b64(photo)).json
    assert body["verdict"] != "RETAKE"
    assert body["quality"]["ok"] is True


def test_blurred_phone_photo_is_still_retake():
    photo = _phone_tile_photo()
    kernel = np.zeros((40, 40))
    kernel[20, :] = 1 / 40
    for blurred in (cv2.GaussianBlur(photo, (0, 0), 3), cv2.filter2D(photo, -1, kernel)):
        quality = assess_photo(blurred)
        assert quality.ok is False
        assert "blurred" in (quality.reason or "")


def test_valid_photo_saves_evidence_image_and_traceability(client, db):
    res = _spot(client)
    assert res.status_code == 200
    body = res.json
    assert body["verdict"] == "PASS" and body["saved"] is True
    assert body["quality"]["ok"] is True
    iid = body["inspection_id"]
    row = db.get_inspection(iid)
    assert row["operator"] == "Nimal"
    assert row["station"] == Config().station_name
    assert row["shift"] and row["shift_date"]
    img = client.get(f"/api/inspections/{iid}/image")
    assert img.status_code == 200
    assert img.mimetype == "image/jpeg"
    assert img.data[:2] == b"\xff\xd8"


def test_retake_override_needs_reason_and_is_recorded(client, db):
    dark = _b64(np.full((480, 640, 3), 5, dtype=np.uint8))
    only_by = _spot(client, dark, override_by="Dilani")
    assert only_by.json["verdict"] == "RETAKE"
    res = _spot(client, dark, override_by="Dilani", override_reason="black glaze")
    assert res.status_code == 200 and res.json["verdict"] == "PASS"
    assert res.json["retake_override"]["by"] == "Dilani"
    row = db.get_inspection(res.json["inspection_id"])
    assert row["retake_override_by"] == "Dilani"
    assert row["retake_override_reason"] == "black glaze"


def test_decode_heic_and_exif_rotation_v13():
    pillow_heif = pytest.importorskip("pillow_heif")
    pillow_heif.register_heif_opener()
    source = Image.fromarray(cv2.cvtColor(tile_image(640, 480), cv2.COLOR_BGR2RGB))
    heif = pillow_heif.from_pillow(source)
    buf = io.BytesIO()
    heif.save(buf, quality=90)
    decoded = decode_image_bytes(buf.getvalue())
    assert decoded is not None and decoded.shape == (480, 640, 3)

    exif = Image.Exif()
    exif[274] = 6  # rotate 90 degrees
    jpg = io.BytesIO()
    Image.new("RGB", (640, 480), (120, 140, 160)).save(jpg, format="JPEG", exif=exif)
    rotated = decode_image_bytes(jpg.getvalue())
    assert rotated is not None and rotated.shape[:2] == (640, 480)


def test_corrupt_image_is_400(client):
    res = client.post(
        "/api/inspect/image",
        json={"image_base64": "not-base64", "operator": "Nimal"},
    )
    assert res.status_code == 400 and "error" in res.json


# ---- Verdict edge cases (V15, V19, V20) ------------------------------------


def test_v15_exact_review_threshold_boundaries():
    th = Thresholds()

    def d(kind, conf, x=0):
        return {"type": kind, "confidence": conf, "bbox": [x, 0, x + 50, 50]}

    assert spot_check_verdict([d("edge_chipping", 0.40)], th) == "REVIEW"
    assert spot_check_verdict([d("edge_chipping", 0.3999)], th) == "PASS"
    assert (
        spot_check_verdict([d("edge_chipping", 0.40), d("surface_defect", 0.40, x=200)], th)
        == "FAIL"
    )
    assert spot_check_verdict([d("line_crack", 0.59)], th) == "REVIEW"
    assert spot_check_verdict([d("line_crack", 0.60)], th) == "FAIL"
    assert line_run_verdict({"edge_chipping_count": 4}, th) == "REVIEW"
    assert line_run_verdict({"edge_chipping_count": 5}, th) == "FAIL"
    assert line_run_verdict({"line_crack_count": 1}, th, [0.59]) == "REVIEW"
    assert line_run_verdict({"line_crack_count": 1}, th, [0.60]) == "FAIL"
    strict = Thresholds(crack_always_fails=True)
    assert line_run_verdict({"line_crack_count": 1}, strict, [0.25]) == "FAIL"


def test_v20_same_class_split_boxes_merge_but_other_classes_do_not():
    a = {"type": "line_crack", "confidence": 0.55, "bbox": [0, 0, 100, 100]}
    b = {"type": "line_crack", "confidence": 0.45, "bbox": [40, 0, 140, 100]}  # IoU 0.43
    other = {"type": "edge_chipping", "confidence": 0.5, "bbox": [40, 0, 140, 100]}
    inside = {"type": "line_crack", "confidence": 0.35, "bbox": [10, 10, 60, 60]}
    assert [d["confidence"] for d in merge_overlaps([a, b])] == [0.55]
    assert len(merge_overlaps([a, other])) == 2
    assert [d["confidence"] for d in merge_overlaps([a, inside])] == [0.55]


def test_v19_tracker_keeps_highest_confidence_of_a_crack():
    box = (462, 0, 562, 100, 0.0, 2)
    frames = [
        [(box[0], box[1], box[2], box[3], 0.30, 2)],
        [(box[0], box[1], box[2], box[3], 0.55, 2)],
        [(box[0], box[1], box[2], box[3], 0.35, 2)],
    ]
    counter = DefectCounter(predict=ScriptedPredictor(frames), class_names=CLASSES, line_x=512)
    blank = np.zeros((768, 1024, 3), dtype=np.uint8)
    for _ in frames:
        counter.process_frame(blank)
    assert counter.counts["line_crack_count"] == 1
    assert counter.counted_confidences("line_crack") == [0.55]


# ---- CF-2502 / CF-2505: no false PASS, frozen thresholds, operator ---------


def test_v17_zero_frame_run_is_incomplete(client, worker, db):
    assert _start(client).status_code == 201
    worker.frames_processed = 0
    res = client.post("/api/detection/stop")
    assert res.json["verdict"] == "INCOMPLETE"
    [row] = db.list_inspections()
    assert row["status"] == "incomplete" and row["ai_verdict"] is None


def test_real_worker_counts_processed_frames():
    class Capture:
        def __init__(self):
            self.frames = [np.zeros((768, 1024, 3), dtype=np.uint8)]

        def isOpened(self):
            return True

        def read(self):
            return (True, self.frames.pop()) if self.frames else (False, None)

        def release(self):
            pass

    counter = DefectCounter(predict=ScriptedPredictor([]), class_names=CLASSES)
    detection = DetectionWorker(
        lambda: counter, source="clip", capture_factory=lambda _s: Capture()
    )
    detection.start()
    detection._thread.join(timeout=5)  # noqa: SLF001
    assert detection.frames_processed == 1


def test_v18_model_error_and_missing_classes_never_pass(tmp_path):
    cfg = Config(db_path=tmp_path / "err.db")
    db = Database(cfg.db_path)

    def boom(_frame):
        raise RuntimeError("model crashed")

    client = create_app(cfg, db=db, predictor=boom).test_client()
    res = _spot(client)
    assert res.status_code == 500 and "error" in res.json
    assert db.list_inspections(include_demo=True, include_deleted=True) == []

    empty_classes = tmp_path / "classes.txt"
    empty_classes.write_text("", encoding="utf-8")
    cfg2 = Config(db_path=tmp_path / "empty.db", classes_path=empty_classes)
    client2 = create_app(cfg2, db=Database(cfg2.db_path), predictor=lambda _f: []).test_client()
    res2 = _spot(client2)
    assert res2.status_code == 500 and "Class list" in res2.json["error"]


def test_v16_run_keeps_start_provenance(client, worker, db):
    assert _start(client).status_code == 201
    assert client.put("/api/settings/thresholds", json={"fail": 0.7}).status_code == 409
    client.post("/api/detection/stop")
    [row] = db.list_inspections()
    assert row["fail_conf"] == 0.6
    assert row["rule_version"] == "2026.12-2"
    client.put("/api/settings/thresholds", json={"fail": 0.7})
    assert _start(client, batch_id="B2").status_code == 201
    client.post("/api/detection/stop")
    latest = db.list_inspections()[0]
    assert latest["fail_conf"] == 0.7


def test_operator_is_required_and_station_and_shift_are_recorded(client, db):
    res = client.post("/api/detection/start", json={"batch_id": "B1", "tile_size": "60x60"})
    assert res.status_code == 400 and "operator" in res.json["error"]
    cfg = Config(station_name="Line-2 PC")
    app = create_app(cfg, worker=FakeWorker(), db=db, predictor=lambda _f: [])
    c2 = app.test_client()
    res = c2.post(
        "/api/detection/start",
        json={"batch_id": "B1", "tile_size": "60x60", "operator": "Nimal"},
    )
    assert res.status_code == 201
    c2.post("/api/detection/stop")
    row = db.list_inspections()[0]
    assert row["operator"] == "Nimal" and row["station"] == "Line-2 PC"
    assert row["shift"] in {"A", "B", "C"} and row["shift_date"]


def test_v24_takeover_updates_operator_and_is_logged(client, worker, db):
    assert _start(client).status_code == 201
    iid = client.get("/api/detection/status").json["inspection_id"]
    res = client.post(f"/api/inspections/{iid}/takeover", json={"operator": "Dilani"})
    assert res.status_code == 200
    assert res.json["operator"] == "Dilani" and res.json["taken_over_by"] == "Dilani"
    assert res.json["taken_over_at"]
    client.post("/api/detection/stop")
    again = client.post(f"/api/inspections/{iid}/takeover", json={"operator": "Ana"})
    assert again.status_code == 409


# ---- CF-2504: batches ------------------------------------------------------


def test_batch_id_normalisation_and_validation():
    assert normalize_batch_id("  b-001\u00a0 ") == "B-001"
    assert normalize_batch_id("b\u200b001\t") == "B001"
    assert normalize_batch_id("Box   12") == "BOX 12"
    with pytest.raises(ValueError):
        validate_batch_id("   ")
    for bad in ("A/B", "../x", "A'B", "X" * 65):
        with pytest.raises(ValueError):
            validate_batch_id(bad)
    assert validate_batch_id("b-12", r"B-\d+") == "B-12"
    with pytest.raises(ValueError):
        validate_batch_id("C-12", r"B-\d+")


def test_start_normalises_batch_and_warns_on_tile_size_change(db):
    app = create_app(
        Config(batch_pattern=r"^B-\d+$"), worker=FakeWorker(), db=db, predictor=lambda _f: []
    )
    client = app.test_client()
    body = {"batch_id": " b-100\u00a0", "tile_size": "60x60", "operator": "Nimal"}
    assert client.post("/api/detection/start", json=body).status_code == 201
    client.post("/api/detection/stop")
    assert db.list_inspections()[0]["batch_id"] == "B-100"

    bad = client.post(
        "/api/detection/start",
        json={"batch_id": "A/1", "tile_size": "60x60", "operator": "Nimal"},
    )
    assert bad.status_code == 400
    mismatch = client.post(
        "/api/detection/start",
        json={"batch_id": "B-100", "tile_size": "30x30", "operator": "Nimal"},
    )
    assert mismatch.status_code == 409
    assert mismatch.json["warning"] == "tile_size_mismatch"
    assert mismatch.json["existing_tile_sizes"] == ["60x60"]
    confirmed = client.post(
        "/api/detection/start",
        json={
            "batch_id": "B-100",
            "tile_size": "30x30",
            "operator": "Nimal",
            "confirm_tile_size": True,
        },
    )
    assert confirmed.status_code == 201
    client.post("/api/detection/stop")


def test_batch_view_combines_records_and_old_spelling(client, db, tmp_path):
    r1 = _spot(client, batch_id="b-001", tile_size="60x60")
    assert r1.json["batch_id"] == "B-001"
    db.record_spot_check(
        "B-001",
        "60x60",
        {**ZERO, "line_crack_count": 1},
        "FAIL",
        operator="Dilani",
        station="Line-1",
        shift="B",
        shift_date="2026-12-19",
    )
    res = client.get("/api/batches/b-001")
    assert res.status_code == 200
    body = res.json
    assert body["batch_id"] == "B-001"
    assert body["disposition"] == "FAIL"
    assert body["verdict_counts"]["FAIL"] == 1 and body["verdict_counts"]["PASS"] == 1
    assert len(body["records"]) == 2
    assert "Line-1" in body["by_station"] and "B" in body["by_shift"]

    # B10: an old lowercase row is found by search and batch view, then merged
    old_path = tmp_path / "old.db"
    old_db = Database(old_path)
    old_db.record_spot_check("OLD-1", "60x60", ZERO, "PASS")
    old_db._conn.execute("UPDATE inspections SET batch_id = 'old-1' WHERE batch_id = 'OLD-1'")  # noqa: SLF001
    old_db._conn.commit()  # noqa: SLF001
    app = create_app(Config(db_path=old_path), db=old_db, predictor=lambda _f: [])
    c2 = app.test_client()
    assert c2.get("/api/history?batch_id=OLD-1").json[0]["batch_id"] == "old-1"
    assert c2.get("/api/batches/old-1").json["verdict_counts"]["PASS"] == 1
    merged = c2.post(
        "/api/batches/merge",
        json={"source": "old-1", "target": "new-1", "corrected_by": "Ana", "reason": "typo"},
    )
    assert merged.status_code == 200 and merged.json["merged"] == 1
    view = c2.get("/api/batches/NEW-1").json
    assert view["verdict_counts"]["PASS"] == 1 and view["corrections"]


def test_batch_view_reports_no_production_records_for_demo(client, db):
    res = _spot(client, is_demo=True)
    assert res.json["is_demo"] is True
    iid = res.json["inspection_id"]
    view = client.get("/api/batches/SPOT-1").json
    assert view["disposition"] is None
    assert view["message"] == "No production records" and view["records"] == []
    assert db.summary()["total_inspections"] == 0
    assert db.summary(include_demo=True)["total_inspections"] == 1
    assert client.get("/api/history").json == []
    assert len(client.get("/api/history?include_demo=true").json) == 1
    assert "SPOT-1" not in client.get("/api/history/export").get_data(as_text=True)
    assert "SPOT-1" in client.get("/api/history/export?include_demo=true").get_data(as_text=True)
    marked = client.post(f"/api/inspections/{iid}/demo", json={"is_demo": False})
    assert marked.status_code == 200 and marked.json["is_demo"] == 0


def test_history_date_range_filter(client, db):
    today = datetime.now(UTC).date()
    _spot(client)
    assert len(client.get(f"/api/history?date_from={today}&date_to={today}").json) == 1
    yesterday = today - timedelta(days=1)
    assert client.get(f"/api/history?date_from={yesterday}&date_to={yesterday}").json == []
    assert client.get("/api/history?date_from=bad-date").status_code == 400


# ---- CF-2506: handoff and shifts -------------------------------------------


def test_shift_calendar_overnight_and_timezone():
    shifts = parse_shifts(DEFAULT_SHIFTS)
    assert [s.name for s in shifts] == ["A", "B", "C"]
    seven = datetime(2026, 12, 19, 7, 0, tzinfo=UTC)
    assert resolve_shift(seven, "UTC", shifts) == ("A", "2026-12-19")
    assert resolve_shift(datetime(2026, 12, 19, 23, 30, tzinfo=UTC), "UTC", shifts) == (
        "C",
        "2026-12-19",
    )
    # 02:00 on the 20th is still the overnight C shift that started on the 19th
    assert resolve_shift(datetime(2026, 12, 20, 2, 0, tzinfo=UTC), "UTC", shifts) == (
        "C",
        "2026-12-19",
    )
    # 02:00 UTC is 07:30 in Colombo, which is shift A on the same local date
    assert resolve_shift(datetime(2026, 12, 20, 2, 0, tzinfo=UTC), "Asia/Colombo", shifts) == (
        "A",
        "2026-12-20",
    )
    shift, day = previous_shift(datetime(2026, 12, 19, 15, 0, tzinfo=UTC), "UTC", shifts)
    assert (shift.name, day.isoformat()) == ("A", "2026-12-19")
    start, end = shift_window(shift, day, "UTC")
    assert start.isoformat() == "2026-12-19T06:00:00+00:00"
    assert end.isoformat() == "2026-12-19T14:00:00+00:00"


def test_handoff_summary_and_carry_over(client, db):
    db.record_spot_check(
        "B-1",
        "60x60",
        {**ZERO, "edge_chipping_count": 2},
        "REVIEW",
        operator="Nimal",
        station="Line-1",
        shift="A",
        shift_date="2026-12-19",
    )
    db.record_spot_check(
        "B-1",
        "60x60",
        ZERO,
        "PASS",
        operator="Nimal",
        station="Line-1",
        shift="A",
        shift_date="2026-12-19",
    )
    old = db.record_spot_check(
        "B-0",
        "60x60",
        ZERO,
        "REVIEW",
        operator="Dilani",
        station="Line-1",
        shift="C",
        shift_date="2026-12-18",
    )
    # started_at defaults to the real clock; pin it so the review's age is measured from the
    # night before the handoff window, whatever day the test runs
    with db._lock, db._conn:
        db._conn.execute(
            "UPDATE inspections SET started_at = ? WHERE id = ?", ("2026-12-18T23:00:00+00:00", old)
        )
    inc = db.start_inspection(
        "B-2", "60x60", operator="Nimal", station="Line-1", shift="A", shift_date="2026-12-19"
    )
    db.finish_inspection(inc, ZERO, incomplete=True)
    running = db.start_inspection(
        "B-3", "60x60", operator="Nimal", station="Line-1", shift="B", shift_date="2026-12-19"
    )
    db.add_note("Watch kiln", "Crack rate up", author="Dilani", carry_over=True)

    res = client.get("/api/handoff?at=2026-12-19T15:00:00Z")
    assert res.status_code == 200
    body = res.json
    assert body["shift"]["name"] == "A" and body["shift"]["date"] == "2026-12-19"
    assert body["inspections_by_verdict"]["REVIEW"] == 1
    assert body["inspections_by_verdict"]["PASS"] == 1
    assert body["inspections_by_verdict"]["INCOMPLETE"] == 1
    assert body["defects_by_type"]["edge_chipping_count"] == 2
    assert [r["id"] for r in body["incomplete_runs"]] == [inc]
    assert [r["id"] for r in body["running"]] == [running]
    open_ids = {r["id"] for r in body["open_reviews"]}
    assert {old, body["open_reviews"][0]["id"]} <= open_ids or len(open_ids) >= 1
    assert any(r["id"] == old and r["age_shifts"] >= 1 for r in body["open_reviews"])
    assert any(n["title"] == "Watch kiln" for n in body["notes"])

    empty = client.get("/api/handoff?at=2020-01-01T15:00:00Z")
    assert empty.json["message"] == "No inspections this shift"
    assert client.get("/api/handoff?at=not-a-date").status_code == 400


# ---- CF-2507 / CF-2508: evidence, soft delete, corrections ----------------


def test_soft_delete_restore_and_correction(client, db):
    iid = _spot(client).json["inspection_id"]
    assert client.delete(f"/api/inspections/{iid}").status_code == 400
    deleted = client.delete(
        f"/api/inspections/{iid}", json={"reason": "duplicate", "deleted_by": "Dilani"}
    )
    assert deleted.status_code == 200 and deleted.json["deleted_by"] == "Dilani"
    assert client.get("/api/history").json == []
    assert client.get("/api/analytics/summary").json["total_inspections"] == 0
    assert client.get(f"/api/inspections/{iid}").json["deleted_at"]
    assert (
        client.delete(
            f"/api/inspections/{iid}", json={"reason": "x", "deleted_by": "A"}
        ).status_code
        == 409
    )
    restored = client.post(f"/api/inspections/{iid}/restore")
    assert restored.status_code == 200 and restored.json["deleted_at"] is None
    assert len(client.get("/api/history").json) == 1

    # beyond 30 days the record cannot be restored
    client.delete(f"/api/inspections/{iid}", json={"reason": "old", "deleted_by": "Dilani"})
    old = (datetime.now(UTC) - timedelta(days=31)).isoformat(timespec="seconds")
    db._conn.execute("UPDATE inspections SET deleted_at = ? WHERE id = ?", (old, iid))  # noqa: SLF001
    db._conn.commit()  # noqa: SLF001
    assert client.post(f"/api/inspections/{iid}/restore").status_code == 409

    fixed = client.post(
        f"/api/inspections/{iid}/batch",
        json={"batch_id": " b-777 ", "corrected_by": "Dilani", "reason": "typo"},
    )
    assert fixed.status_code == 200 and fixed.json["batch_id"] == "B-777"
    bad = client.post(
        f"/api/inspections/{iid}/batch",
        json={"batch_id": "../x", "corrected_by": "Dilani"},
    )
    assert bad.status_code == 400


def test_reopen_review_v21_updates_batch_disposition(client, db):
    iid = db.record_spot_check("B-1", "60x60", ZERO, "REVIEW")
    res = client.post(
        f"/api/inspections/{iid}/resolve",
        json={"verdict": "PASS", "reason": "glaze vein", "resolved_by": "Dilani"},
    )
    assert res.status_code == 200
    assert client.get("/api/batches/B-1").json["disposition"] == "PASS"
    reopened = client.post(
        f"/api/inspections/{iid}/reopen",
        json={"reason": "new customer claim", "reopened_by": "Dilani"},
    )
    assert reopened.status_code == 200
    assert reopened.json["final_verdict"] == "REVIEW"
    assert reopened.json["resolved_by"] is None
    assert client.get("/api/batches/B-1").json["disposition"] == "REVIEW"
    assert (
        client.post(
            f"/api/inspections/{iid}/reopen", json={"reason": "x", "reopened_by": "A"}
        ).status_code
        == 409
    )
    events = db._conn.execute("SELECT action FROM review_events").fetchall()  # noqa: SLF001
    assert [e["action"] for e in events] == ["resolve", "reopen"]


def test_notes_backend(client):
    assert client.post("/api/notes", json={"title": "T", "message": "M"}).status_code == 400
    res = client.post(
        "/api/notes",
        json={
            "title": "Check pallet",
            "message": "Chip on corner",
            "author": "Nimal",
            "batch_id": " b-001 ",
            "carry_over": True,
        },
    )
    assert res.status_code == 201
    note = res.json
    assert note["batch_id"] == "B-001" and note["carry_over"] == 1
    assert len(client.get("/api/notes?batch_id=B-001").json) == 1
    assert client.delete(f"/api/notes/{note['id']}").status_code == 204
    assert client.delete(f"/api/notes/{note['id']}").status_code == 404


# ---- CF-2509: API key ------------------------------------------------------


def test_api_key_protects_api_but_not_health(db):
    cfg = Config(api_key="s3cret")
    client = create_app(cfg, worker=FakeWorker(), db=db, predictor=lambda _f: []).test_client()
    assert client.get("/api/health").status_code == 200
    assert client.get("/api/history").status_code == 401
    assert client.get("/api/history", headers={"X-API-Key": "wrong"}).status_code == 401
    assert "error" in client.get("/api/history").json
    ok = client.get("/api/history", headers={"X-API-Key": "s3cret"})
    assert ok.status_code == 200
    start = client.post(
        "/api/detection/start",
        json={"batch_id": "B1", "tile_size": "60x60", "operator": "Nimal"},
        headers={"X-API-Key": "s3cret"},
    )
    assert start.status_code == 201


def test_assess_photo_accepts_valid_tile():
    quality = assess_photo(tile_image())
    assert quality.ok is True and quality.tiles == 1


# ---- S7: handoff saved at shift end -----------------------------------------


def _handoff_app(worker, db, now):
    app = create_app(Config(), worker=worker, db=db, predictor=lambda _f: [])
    app.testing = True
    scheduler = app.extensions["ceraflaw"]["handoff_scheduler"]
    scheduler.clock = lambda: now[0]
    return app, scheduler


def test_handoff_snapshot_saved_once_per_ended_shift(worker, db):
    db.record_spot_check(
        "B-7", "60x60", ZERO, "PASS", operator="Nimal", shift="A", shift_date="2026-12-19"
    )
    now = [datetime(2026, 12, 19, 14, 5, tzinfo=UTC)]  # shift A (06:00-14:00 UTC) just ended
    app, scheduler = _handoff_app(worker, db, now)

    saved = scheduler.run_pending()
    assert saved is not None
    assert (saved["shift"], saved["shift_date"]) == ("A", "2026-12-19")
    assert saved["summary"]["inspections_by_verdict"]["PASS"] == 1
    assert scheduler.run_pending() is None  # already saved, nothing new

    # a record added later does not change what the next shift was shown
    db.record_spot_check(
        "B-7", "60x60", ZERO, "FAIL", operator="Nimal", shift="A", shift_date="2026-12-19"
    )
    scheduler.run_pending()
    kept = db.get_handoff_snapshot("A", "2026-12-19")
    assert kept["summary"]["inspections_by_verdict"]["FAIL"] == 0

    now[0] = datetime(2026, 12, 19, 22, 1, tzinfo=UTC)  # shift B ended with no records
    saved_b = scheduler.run_pending()
    assert saved_b["shift"] == "B"
    assert saved_b["summary"]["message"] == "No inspections this shift"  # S11

    client = app.test_client()
    listed = client.get("/api/handoffs").json
    assert [(s["shift"], s["shift_date"]) for s in listed] == [
        ("B", "2026-12-19"),
        ("A", "2026-12-19"),
    ]
    one = client.get("/api/handoffs/2026-12-19/A")
    assert one.status_code == 200 and one.json["summary"]["shift"]["name"] == "A"
    assert client.get("/api/handoffs/2026-12-19/C").status_code == 404
    assert client.get("/api/handoffs/19-12-2026/A").status_code == 400
    assert client.get("/api/handoffs?limit=x").status_code == 400


def test_handoff_scheduler_survives_a_build_error(worker, db):
    now = [datetime(2026, 12, 19, 14, 5, tzinfo=UTC)]
    _app, scheduler = _handoff_app(worker, db, now)

    def broken(_now):
        raise RuntimeError("disk full")

    scheduler.build = broken
    assert scheduler.run_pending() is None
    assert scheduler.last_error == "disk full"
    assert db.list_handoff_snapshots() == []


def test_handoff_snapshots_need_the_api_key(worker, db, monkeypatch):
    monkeypatch.setenv("CERAFLAW_API_KEY", "s3cret-key-value")
    app = create_app(Config(), worker=worker, db=db, predictor=lambda _f: [])
    client = app.test_client()
    assert client.get("/api/handoffs").status_code == 401
    ok = client.get("/api/handoffs", headers={"X-API-Key": "s3cret-key-value"})
    assert ok.status_code == 200
