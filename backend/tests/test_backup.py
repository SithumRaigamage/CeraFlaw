"""Backups of the database and evidence images (CF-2308)."""

from __future__ import annotations

import json
import sqlite3
import zipfile
from datetime import UTC, datetime, time, timedelta

import pytest

from ceraflaw import backup as bk
from ceraflaw.app import create_app
from ceraflaw.config import Config
from ceraflaw.db import Database

ZERO = {"edge_chipping_count": 0, "surface_defect_count": 0, "line_crack_count": 0}
T0 = datetime(2026, 12, 20, 2, 0, 0, tzinfo=UTC)


class Clock:
    def __init__(self, now: datetime = T0) -> None:
        self.now = now

    def __call__(self) -> datetime:
        return self.now


@pytest.fixture
def station(tmp_path):
    """A file database with two records and one evidence image."""
    db = Database(tmp_path / "data" / "ceraflaw.db")
    images = tmp_path / "data" / "images"
    images.mkdir()
    first = db.record_spot_check("B-1", "60x60", ZERO, "PASS")
    (images / f"{first}.jpg").write_bytes(b"\xff\xd8 fake jpeg \xff\xd9")
    db.set_image_path(first, str(images / f"{first}.jpg"))
    db.record_spot_check("B-1", "60x60", {**ZERO, "line_crack_count": 1}, "FAIL")
    yield db, images, tmp_path / "backups"
    db.close()


def manager_for(station, clock=None, retention=30):
    db, images, backups = station
    return bk.BackupManager(db, images, backups, retention, clock or Clock())


# ---------------------------------------------------------------- create / list / verify


def test_backup_contains_database_images_and_manifest(station):
    manager = manager_for(station)
    entry = manager.create()
    assert entry["name"] == "ceraflaw-backup-20261220T020000Z.zip"
    assert entry["inspections"] == 2 and entry["images"] == 1 and entry["readable"]
    with zipfile.ZipFile(manager.backup_dir / entry["name"]) as zf:
        names = set(zf.namelist())
        manifest = json.loads(zf.read("manifest.json"))
    assert names == {"ceraflaw.db", "images/1.jpg", "manifest.json"}
    assert set(manifest["files"]) == {"ceraflaw.db", "images/1.jpg"}
    assert manifest["created_at"] == "2026-12-20T02:00:00+00:00"
    assert not any(p.name.startswith(".tmp") for p in manager.backup_dir.iterdir())


def test_backup_is_consistent_while_the_database_is_in_use(station):
    db, _, _ = station
    running = db.start_inspection("B-2", "60x60")
    manager = manager_for(station)
    entry = manager.create()
    with zipfile.ZipFile(manager.backup_dir / entry["name"]) as zf:
        zf.extract("ceraflaw.db", manager.backup_dir / "x")
    with sqlite3.connect(manager.backup_dir / "x" / "ceraflaw.db") as conn:
        status = conn.execute("SELECT status FROM inspections WHERE id = ?", (running,)).fetchone()
    assert status == ("running",)  # copied as is; the live run was not touched
    assert db.get_inspection(running)["status"] == "running"


def test_two_backups_in_the_same_second_get_distinct_names(station):
    manager = manager_for(station)
    first, second = manager.create(), manager.create()
    assert first["name"] != second["name"]
    assert second["name"] == "ceraflaw-backup-20261220T020000Z-2.zip"
    assert [e["name"] for e in manager.list()][0] == second["name"]


def test_only_one_backup_runs_at_a_time(station):
    manager = manager_for(station)
    manager._write_lock.acquire()
    try:
        assert manager.running
        with pytest.raises(bk.BackupInProgress):
            manager.create()
    finally:
        manager._write_lock.release()


def test_failed_backup_records_the_error_and_leaves_nothing(station, monkeypatch):
    manager = manager_for(station)

    def broken(_dest):
        raise OSError("disk full")

    monkeypatch.setattr(manager.db, "backup_to", broken)
    with pytest.raises(OSError):
        manager.create()
    assert manager.last_error == "disk full"
    assert manager.list() == []
    monkeypatch.undo()
    manager.create()
    assert manager.last_error is None


def test_verify_detects_a_tampered_backup(station):
    manager = manager_for(station)
    name = manager.create()["name"]
    assert manager.verify(name)["ok"]

    path = manager.backup_dir / name
    with zipfile.ZipFile(path) as zf:
        members = {n: zf.read(n) for n in zf.namelist()}
    members["images/1.jpg"] = b"changed"
    with zipfile.ZipFile(path, "w") as zf:
        for member, data in members.items():
            zf.writestr(member, data)
    result = manager.verify(name)
    assert not result["ok"]
    assert result["problems"] == ["images/1.jpg does not match its checksum"]

    path.write_bytes(b"not a zip")
    assert "not a readable backup" in manager.verify(name)["problems"][0]


def test_path_for_accepts_only_backup_names(station):
    manager = manager_for(station)
    name = manager.create()["name"]
    assert manager.path_for(name) is not None
    for bad in ("../data/ceraflaw.db", "ceraflaw.db", f"../backups/{name}", "x.zip"):
        assert manager.path_for(bad) is None
    with pytest.raises(LookupError):
        manager.verify("../../etc/passwd")


# ---------------------------------------------------------------- retention


def test_prune_keeps_retention_days_and_always_the_newest(station):
    clock = Clock(T0 - timedelta(days=40))
    manager = manager_for(station, clock, retention=30)
    old = manager.create()["name"]
    clock.now = T0 - timedelta(days=10)
    recent = manager.create()["name"]
    clock.now = T0
    assert manager.prune() == [old]
    assert [e["name"] for e in manager.list()] == [recent]

    clock.now = T0 + timedelta(days=100)
    assert manager.prune() == []  # the newest backup is never deleted
    assert [e["name"] for e in manager.list()] == [recent]


def test_create_prunes_automatically(station):
    clock = Clock(T0 - timedelta(days=31))
    manager = manager_for(station, clock, retention=30)
    manager.create()
    clock.now = T0
    manager.create()
    assert len(manager.list()) == 1


def test_retention_must_be_positive(station):
    with pytest.raises(ValueError):
        manager_for(station, retention=0)


# ---------------------------------------------------------------- schedule


def test_backup_due_at_the_nightly_slot_and_after_downtime():
    at = time(2, 0)
    before = datetime(2026, 12, 20, 1, 59, tzinfo=UTC)
    after = datetime(2026, 12, 20, 2, 1, tzinfo=UTC)
    last_night = datetime(2026, 12, 19, 2, 0, 30, tzinfo=UTC)
    assert not bk.backup_due(before, last_night, at, "UTC")
    assert bk.backup_due(after, last_night, at, "UTC")
    assert bk.backup_due(after, None, at, "UTC")  # never backed up
    # off for three days: one backup as soon as it is running again
    assert bk.backup_due(after + timedelta(days=3), last_night, at, "UTC")
    assert bk.next_run(before, last_night, at, "UTC") == datetime(2026, 12, 20, 2, 0, tzinfo=UTC)
    assert bk.next_run(after, None, at, "UTC") == after


def test_backup_slot_uses_the_station_time_zone():
    # 02:00 in Colombo (UTC+05:30) is 20:30 UTC the day before
    now = datetime(2026, 12, 19, 21, 0, tzinfo=UTC)
    assert bk.last_slot(now, time(2, 0), "Asia/Colombo") == datetime(
        2026, 12, 19, 20, 30, tzinfo=UTC
    )


def test_parse_backup_time():
    assert bk.parse_backup_time("2:05") == time(2, 5)
    for bad in ("24:00", "02:60", "2am", ""):
        with pytest.raises(ValueError):
            bk.parse_backup_time(bad)


def test_scheduler_runs_once_per_slot(station):
    clock = Clock(datetime(2026, 12, 20, 2, 1, tzinfo=UTC))
    scheduler = bk.BackupScheduler(manager_for(station, clock), time(2, 0), "UTC")
    assert scheduler.run_pending() is not None
    assert scheduler.run_pending() is None  # already backed up for this slot
    clock.now += timedelta(days=1)
    assert scheduler.run_pending() is not None
    assert len(scheduler.manager.list()) == 2


def test_scheduler_survives_a_failing_backup(station, monkeypatch):
    scheduler = bk.BackupScheduler(manager_for(station), time(2, 0), "UTC")

    def broken(_dest):
        raise OSError("share offline")

    monkeypatch.setattr(scheduler.manager.db, "backup_to", broken)
    assert scheduler.run_pending() is None
    assert scheduler.manager.last_error == "share offline"


# ---------------------------------------------------------------- restore


def test_restore_replaces_data_and_keeps_the_previous_files(station, tmp_path):
    db, images, _ = station
    manager = manager_for(station)
    name = manager.create()["name"]
    archive = manager.backup_dir / name
    db.record_spot_check("B-9", "60x60", ZERO, "PASS")  # made after the backup
    db.close()

    target_db = tmp_path / "data" / "ceraflaw.db"
    result = bk.restore_archive(archive, target_db, images, clock=Clock(T0 + timedelta(hours=1)))
    assert result["ok"] and result["inspections"] == 2
    assert any(
        p.endswith("ceraflaw.db.pre-restore-20261220T030000Z") for p in result["previous_files"]
    )
    assert (tmp_path / "data" / "images.pre-restore-20261220T030000Z" / "1.jpg").exists()

    restored = Database(target_db)
    try:
        rows = restored.list_inspections(limit=10, include_demo=True)
        assert {r["batch_id"] for r in rows} == {"B-1"}
        assert restored.get_inspection(1)["image_path"] == str(images / "1.jpg")
        assert (images / "1.jpg").read_bytes() == b"\xff\xd8 fake jpeg \xff\xd9"
    finally:
        restored.close()


def test_restore_to_another_folder_repoints_evidence_images(station, tmp_path):
    manager = manager_for(station)
    archive = manager.backup_dir / manager.create()["name"]
    new_db, new_images = tmp_path / "new" / "ceraflaw.db", tmp_path / "new" / "images"
    bk.restore_archive(archive, new_db, new_images)
    with sqlite3.connect(new_db) as conn:
        (path,) = conn.execute("SELECT image_path FROM inspections WHERE id = 1").fetchone()
    assert path == str(new_images / "1.jpg")


def test_restore_refuses_a_bad_backup_and_ignores_unsafe_members(station, tmp_path):
    manager = manager_for(station)
    archive = manager.backup_dir / manager.create()["name"]
    bad = tmp_path / "ceraflaw-backup-20261220T020000Z.zip"
    bad.write_bytes(b"junk")
    with pytest.raises(ValueError, match="verification"):
        bk.restore_archive(bad, tmp_path / "x" / "db", tmp_path / "x" / "images")

    # zip slip: an extra member that tries to climb out of images/ is skipped
    with zipfile.ZipFile(archive, "a") as zf:
        zf.writestr("images/../../evil.jpg", b"x")
    out = tmp_path / "out"
    bk.restore_archive(archive, out / "ceraflaw.db", out / "images")
    assert not (tmp_path / "evil.jpg").exists() and not (out / "evil.jpg").exists()
    assert sorted(p.name for p in (out / "images").iterdir()) == ["1.jpg"]


def test_cli_backup_does_not_touch_running_runs(station, monkeypatch, capsys):
    db, _, backups = station
    running = db.start_inspection("B-2", "60x60")
    monkeypatch.setenv("CERAFLAW_DB_PATH", db.path)
    monkeypatch.setenv("CERAFLAW_BACKUP_DIR", str(backups))
    assert bk.main(["create"]) == 0
    assert json.loads(capsys.readouterr().out)["inspections"] == 3
    assert db.get_inspection(running)["status"] == "running"
    assert bk.main(["list"]) == 0
    name = json.loads(capsys.readouterr().out)[0]["name"]
    assert bk.main(["verify", name]) == 0
    with pytest.raises(SystemExit):
        bk.main(["restore", name])  # needs --yes


# ---------------------------------------------------------------- API


@pytest.fixture
def api(tmp_path):
    db = Database(tmp_path / "ceraflaw.db")
    db.record_spot_check("B-1", "60x60", ZERO, "PASS")
    cfg = Config(db_path=tmp_path / "ceraflaw.db", backup_dir=str(tmp_path / "backups"))
    app = create_app(cfg, db=db, worker=object.__new__(type("W", (), {"running": False})))
    app.testing = True
    yield app.test_client(), app
    db.close()


def test_api_create_list_download_and_verify(api):
    client, _ = api
    listing = client.get("/api/backups").json
    assert listing["enabled"] is True and listing["backups"] == []
    assert listing["retention_days"] == 30 and listing["schedule_time"] == "02:00"
    assert listing["next_run"] is not None and listing["running"] is False

    created = client.post("/api/backups")
    assert created.status_code == 201
    name = created.json["name"]
    assert created.json["inspections"] == 1

    assert [b["name"] for b in client.get("/api/backups").json["backups"]] == [name]
    download = client.get(f"/api/backups/{name}")
    assert download.status_code == 200
    assert download.mimetype == "application/zip"
    assert name in download.headers["Content-Disposition"]
    assert download.data[:2] == b"PK"
    download.close()

    verified = client.post(f"/api/backups/{name}/verify")
    assert verified.status_code == 200 and verified.json["ok"] is True


def test_api_rejects_unknown_and_traversal_names(api):
    client, _ = api
    for bad in ("nope.zip", "..%2Fceraflaw.db", "ceraflaw.db"):
        assert client.get(f"/api/backups/{bad}").status_code == 404
        assert client.post(f"/api/backups/{bad}/verify").status_code == 404


def test_api_backup_in_progress_and_failure(api, monkeypatch):
    client, app = api
    manager = app.extensions["ceraflaw"]["backups"]
    manager._write_lock.acquire()
    try:
        assert client.post("/api/backups").status_code == 409
    finally:
        manager._write_lock.release()

    def broken(_dest):
        raise OSError("disk full")

    monkeypatch.setattr(manager.db, "backup_to", broken)
    res = client.post("/api/backups")
    assert res.status_code == 500 and "disk full" in res.json["error"]
    assert client.get("/api/backups").json["last_error"] == "disk full"


def test_api_backups_need_the_api_key(tmp_path):
    db = Database(":memory:")
    cfg = Config(api_key="s3cret", backup_dir=str(tmp_path / "b"))
    client = create_app(cfg, db=db, worker=object.__new__(type("W", (), {"running": False})))
    client = client.test_client()
    assert client.get("/api/backups").status_code == 401
    assert client.post("/api/backups").status_code == 401
    assert client.get("/api/backups", headers={"X-API-Key": "s3cret"}).status_code == 200


def test_disabled_backups_report_no_next_run(tmp_path):
    cfg = Config(backup_enabled=False, backup_dir=str(tmp_path / "b"))
    app = create_app(cfg, db=Database(":memory:"), worker=object.__new__(type("W", (), {})))
    body = app.test_client().get("/api/backups").json
    assert body["enabled"] is False and body["next_run"] is None


def test_bad_backup_time_stops_start_up(tmp_path):
    with pytest.raises(ValueError, match="BACKUP_TIME"):
        create_app(Config(backup_time="25:00"), db=Database(":memory:"), worker=object())


def test_create_verify_and_restore_close_every_sqlite_handle(station, tmp_path, monkeypatch):
    # Windows cannot delete a temp folder while a SQLite handle is open in it, so a
    # connection left open by ``with sqlite3.connect(...)`` broke create and verify there
    opened: list = []
    real_connect = sqlite3.connect

    class Tracked(sqlite3.Connection):
        def __init__(self, *args, **kwargs):
            super().__init__(*args, **kwargs)
            self.was_closed = False
            opened.append(self)

        def close(self):
            self.was_closed = True
            super().close()

    def connect(*args, **kwargs):
        return real_connect(*args, factory=Tracked, **kwargs)

    monkeypatch.setattr(bk.sqlite3, "connect", connect)
    db, images, _ = station
    manager = manager_for(station)
    name = manager.create()["name"]
    assert manager.verify(name)["ok"]
    db.close()
    bk.restore_archive(manager.backup_dir / name, tmp_path / "data" / "ceraflaw.db", images)
    # the station's Database opened its connection before the patch, so is not counted
    assert opened and all(c.was_closed for c in opened), [c.was_closed for c in opened]
