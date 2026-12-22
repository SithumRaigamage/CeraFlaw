"""Backups of the inspection database and evidence images (CF-2308, ADR 0013).

A backup is one zip file, ``ceraflaw-backup-<UTC stamp>.zip``, holding:

- ``ceraflaw.db``: a consistent copy made with SQLite's online backup API, safe while
  the backend is running and inspections are being written;
- ``images/<id>.jpg``: the spot-check evidence images;
- ``manifest.json``: version, time, row counts and the SHA-256 of every file.

Backups run nightly at ``CERAFLAW_BACKUP_TIME`` (local time in ``CERAFLAW_TIMEZONE``) and
on demand through ``POST /api/backups``; ones older than ``CERAFLAW_BACKUP_RETENTION_DAYS``
are deleted, but the newest is always kept. Restoring replaces the live database, so it
is only offered offline, with the backend stopped::

    python -m ceraflaw.backup list
    python -m ceraflaw.backup create
    python -m ceraflaw.backup verify ceraflaw-backup-20261220T020000Z.zip
    python -m ceraflaw.backup restore /path/to/ceraflaw-backup-....zip --yes
"""

from __future__ import annotations

import argparse
import hashlib
import json
import logging
import os
import re
import shutil
import sqlite3
import sys
import tempfile
import threading
import zipfile
from collections.abc import Callable, Iterator
from contextlib import contextmanager
from datetime import UTC, datetime, time, timedelta
from pathlib import Path
from typing import Any
from zoneinfo import ZoneInfo

from . import __version__

log = logging.getLogger(__name__)

BACKUP_NAME = re.compile(r"^ceraflaw-backup-(\d{8}T\d{6}Z)(?:-(\d+))?\.zip$")
DB_MEMBER = "ceraflaw.db"
MANIFEST_MEMBER = "manifest.json"
IMAGE_PREFIX = "images/"
STAMP = "%Y%m%dT%H%M%SZ"
Clock = Callable[[], datetime]


class SqliteFile:
    """A database file opened read-only for backup, without :class:`Database`'s start-up work.

    ``Database()`` marks running runs INCOMPLETE when it opens, which must never happen
    from the CLI while the backend may be running a line.
    """

    def __init__(self, path: Path | str) -> None:
        self.path = Path(path)

    def backup_to(self, dest: Path) -> None:
        if not self.path.is_file():
            raise FileNotFoundError(f"No database at {self.path}")
        src = sqlite3.connect(f"file:{self.path}?mode=ro", uri=True)
        try:
            with _connect(dest) as out:
                src.backup(out)
        finally:
            src.close()


@contextmanager
def _connect(path: Path | str) -> Iterator[sqlite3.Connection]:
    """Open SQLite, commit on success, and always close.

    ``with sqlite3.connect(...)`` only commits; the open handle then stops Windows from
    deleting the temporary folder (``PermissionError``), which broke create and verify.
    """
    conn = sqlite3.connect(str(path))
    try:
        with conn:
            yield conn
    finally:
        conn.close()


class BackupInProgress(RuntimeError):
    """A backup is already being written."""


def _utc_now() -> datetime:
    return datetime.now(UTC)


def _iso(value: datetime) -> str:
    return value.astimezone(UTC).isoformat(timespec="seconds")


def _sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def backup_time_of(name: str) -> datetime | None:
    """The UTC time a backup was made, from its file name (copies keep their name)."""
    match = BACKUP_NAME.match(name)
    if not match:
        return None
    return datetime.strptime(match.group(1), STAMP).replace(tzinfo=UTC)


def _order(path: Path) -> tuple[datetime, int]:
    """Sort key: time, then the ``-N`` suffix of backups made in the same second."""
    match = BACKUP_NAME.match(path.name)
    assert match is not None
    return backup_time_of(path.name) or datetime.min.replace(tzinfo=UTC), int(match.group(2) or 1)


def parse_backup_time(text: str) -> time:
    """``"02:00"`` -> 02:00. Raises ``ValueError`` for anything else."""
    match = re.fullmatch(r"(\d{1,2}):(\d{2})", text.strip())
    if not match or int(match.group(1)) > 23 or int(match.group(2)) > 59:
        raise ValueError(f"CERAFLAW_BACKUP_TIME must be HH:MM (24 h), not {text!r}")
    return time(int(match.group(1)), int(match.group(2)))


def last_slot(now: datetime, at: time, timezone: str) -> datetime:
    """The most recent scheduled backup time at or before ``now``, in UTC."""
    tz = ZoneInfo(timezone)
    local = now.astimezone(tz)
    slot = datetime.combine(local.date(), at, tzinfo=tz)
    if slot > local:
        slot -= timedelta(days=1)
    return slot.astimezone(UTC)


def backup_due(now: datetime, last_backup: datetime | None, at: time, timezone: str) -> bool:
    """True when no backup was made since the last scheduled slot.

    This also catches up after a power cut: a station that was off at 02:00 backs up as
    soon as it is running again.
    """
    return last_backup is None or last_backup < last_slot(now, at, timezone)


def next_run(now: datetime, last_backup: datetime | None, at: time, timezone: str) -> datetime:
    if backup_due(now, last_backup, at, timezone):
        return now.astimezone(UTC)
    tz = ZoneInfo(timezone)
    slot = last_slot(now, at, timezone).astimezone(tz)
    return datetime.combine(slot.date() + timedelta(days=1), at, tzinfo=tz).astimezone(UTC)


class BackupManager:
    """Creates, lists, verifies and prunes backups. Thread-safe; one backup at a time."""

    def __init__(
        self,
        db: Any,
        image_dir: Path,
        backup_dir: Path,
        retention_days: int = 30,
        clock: Clock = _utc_now,
    ) -> None:
        if retention_days < 1:
            raise ValueError("CERAFLAW_BACKUP_RETENTION_DAYS must be at least 1")
        self.db = db
        self.image_dir = Path(image_dir)
        self.backup_dir = Path(backup_dir)
        self.retention_days = retention_days
        self.clock = clock
        self._write_lock = threading.Lock()
        self.last_error: str | None = None

    @property
    def running(self) -> bool:
        return self._write_lock.locked()

    def path_for(self, name: str) -> Path | None:
        """The file of a backup by name, or None. Only exact backup names are accepted."""
        if not BACKUP_NAME.match(name):
            return None
        path = self.backup_dir / name
        return path if path.is_file() else None

    def _free_name(self, now: datetime) -> str:
        base = f"ceraflaw-backup-{now.strftime(STAMP)}"
        name, n = f"{base}.zip", 1
        while (self.backup_dir / name).exists():
            n += 1
            name = f"{base}-{n}.zip"
        return name

    def create(self) -> dict:
        """Write a new backup, prune old ones, and return its listing entry."""
        if not self._write_lock.acquire(blocking=False):
            raise BackupInProgress("A backup is already running")
        try:
            info = self._create()
            self.last_error = None
            self.prune()
            return info
        except Exception as exc:
            self.last_error = str(exc)
            raise
        finally:
            self._write_lock.release()

    def _create(self) -> dict:
        now = self.clock()
        self.backup_dir.mkdir(parents=True, exist_ok=True)
        name = self._free_name(now)
        with tempfile.TemporaryDirectory(dir=self.backup_dir, prefix=".tmp-") as tmp:
            tmp_dir = Path(tmp)
            db_copy = tmp_dir / DB_MEMBER
            self.db.backup_to(db_copy)
            with _connect(db_copy) as conn:
                inspections = conn.execute("SELECT COUNT(*) FROM inspections").fetchone()[0]
            images = (
                sorted(p for p in self.image_dir.glob("*.jpg") if p.is_file())
                if self.image_dir.is_dir()
                else []
            )
            files = {DB_MEMBER: _sha256_file(db_copy)}
            partial = tmp_dir / f"{name}.partial"
            with zipfile.ZipFile(partial, "w") as zf:
                zf.write(db_copy, DB_MEMBER, compress_type=zipfile.ZIP_DEFLATED)
                for image in images:
                    member = f"{IMAGE_PREFIX}{image.name}"
                    try:
                        files[member] = _sha256_file(image)
                        # JPEGs are already compressed: store them as they are
                        zf.write(image, member, compress_type=zipfile.ZIP_STORED)
                    except OSError:  # deleted between listing and copying
                        files.pop(member, None)
                        log.warning("Skipped evidence image %s", image.name)
                manifest = {
                    "format": 1,
                    "app_version": __version__,
                    "created_at": _iso(now),
                    "inspections": inspections,
                    "images": len(files) - 1,
                    "files": files,
                }
                zf.writestr(MANIFEST_MEMBER, json.dumps(manifest, indent=2))
            target = self.backup_dir / name
            # same folder, so the rename is atomic: a half-written zip is never listed
            os.replace(partial, target)
        log.info("Backup written: %s (%d inspections, %d images)", name, inspections, len(images))
        return self._entry(target, manifest)

    def _entry(self, path: Path, manifest: dict | None = None) -> dict:
        if manifest is None:
            try:
                with zipfile.ZipFile(path) as zf:
                    manifest = json.loads(zf.read(MANIFEST_MEMBER))
            except (OSError, KeyError, ValueError, zipfile.BadZipFile):
                manifest = {}
        made = backup_time_of(path.name)
        return {
            "name": path.name,
            "size_bytes": path.stat().st_size,
            "created_at": manifest.get("created_at") or (_iso(made) if made else None),
            "inspections": manifest.get("inspections"),
            "images": manifest.get("images"),
            "app_version": manifest.get("app_version"),
            "readable": bool(manifest),
        }

    def list(self) -> list[dict]:
        """Backups, newest first."""
        if not self.backup_dir.is_dir():
            return []
        paths = [p for p in self.backup_dir.iterdir() if p.is_file() and BACKUP_NAME.match(p.name)]
        paths.sort(key=_order, reverse=True)
        return [self._entry(p) for p in paths]

    def latest_time(self) -> datetime | None:
        times = [
            backup_time_of(p.name)
            for p in (self.backup_dir.iterdir() if self.backup_dir.is_dir() else [])
            if BACKUP_NAME.match(p.name)
        ]
        return max((t for t in times if t), default=None)

    def prune(self) -> list[str]:
        """Delete backups older than the retention period. The newest one is always kept."""
        cutoff = self.clock() - timedelta(days=self.retention_days)
        entries = self.list()
        removed = []
        for entry in entries[1:]:
            made = backup_time_of(entry["name"])
            if made is not None and made < cutoff:
                (self.backup_dir / entry["name"]).unlink(missing_ok=True)
                removed.append(entry["name"])
        if removed:
            log.info("Removed %d backup(s) past %d days", len(removed), self.retention_days)
        return removed

    def verify(self, name: str) -> dict:
        path = self.path_for(name)
        if path is None:
            raise LookupError(f"Backup {name!r} not found")
        return verify_archive(path)


def verify_archive(path: Path) -> dict:
    """Check a backup: zip CRCs, manifest checksums, and SQLite integrity of the database."""
    problems: list[str] = []
    manifest: dict = {}
    try:
        with zipfile.ZipFile(path) as zf:
            bad = zf.testzip()
            if bad:
                problems.append(f"corrupt member {bad}")
            try:
                manifest = json.loads(zf.read(MANIFEST_MEMBER))
            except (KeyError, ValueError):
                problems.append("manifest.json is missing or unreadable")
            members = set(zf.namelist())
            for member, expected in (manifest.get("files") or {}).items():
                if member not in members:
                    problems.append(f"{member} is missing")
                    continue
                digest = hashlib.sha256()
                with zf.open(member) as fh:
                    for chunk in iter(lambda: fh.read(1 << 20), b""):
                        digest.update(chunk)
                if digest.hexdigest() != expected:
                    problems.append(f"{member} does not match its checksum")
            if DB_MEMBER in members:
                with tempfile.TemporaryDirectory() as tmp:
                    db_path = Path(zf.extract(DB_MEMBER, tmp))
                    with _connect(db_path) as conn:
                        check = conn.execute("PRAGMA integrity_check").fetchone()[0]
                        rows = conn.execute("SELECT COUNT(*) FROM inspections").fetchone()[0]
                    if check != "ok":
                        problems.append(f"database integrity check: {check}")
                    if manifest and rows != manifest.get("inspections"):
                        problems.append(
                            f"database has {rows} inspections, manifest says "
                            f"{manifest.get('inspections')}"
                        )
            else:
                problems.append(f"{DB_MEMBER} is missing")
    except (OSError, zipfile.BadZipFile, sqlite3.DatabaseError) as exc:
        problems.append(f"not a readable backup: {exc}")
    return {
        "name": path.name,
        "ok": not problems,
        "problems": problems,
        "inspections": manifest.get("inspections"),
        "images": manifest.get("images"),
        "created_at": manifest.get("created_at"),
    }


def restore_archive(archive: Path, db_path: Path, image_dir: Path, clock: Clock = _utc_now) -> dict:
    """Replace the database and images with a backup. Run only with the backend stopped.

    Nothing is deleted: the current database (with its ``-wal``/``-shm`` files) and image
    folder are renamed with a ``.pre-restore-<stamp>`` suffix first, so a restore can be
    undone by renaming them back.
    """
    result = verify_archive(archive)
    if not result["ok"]:
        raise ValueError("Backup failed verification: " + "; ".join(result["problems"]))
    stamp = clock().strftime(STAMP)
    kept: list[str] = []
    for path in (db_path, Path(f"{db_path}-wal"), Path(f"{db_path}-shm"), image_dir):
        if path.exists():
            moved = path.with_name(f"{path.name}.pre-restore-{stamp}")
            path.rename(moved)
            kept.append(str(moved))
    db_path.parent.mkdir(parents=True, exist_ok=True)
    image_dir.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as zf:
        with zf.open(DB_MEMBER) as src, db_path.open("wb") as dst:
            shutil.copyfileobj(src, dst)
        for member in zf.namelist():
            if not member.startswith(IMAGE_PREFIX):
                continue
            name = Path(member).name
            # never trust member paths from an archive (zip slip): flat file names only
            if not name or name != member[len(IMAGE_PREFIX) :] or not name.endswith(".jpg"):
                continue
            with zf.open(member) as src, (image_dir / name).open("wb") as dst:
                shutil.copyfileobj(src, dst)
    # evidence paths are absolute; point them at this machine's image folder
    with _connect(db_path) as conn:
        rows = conn.execute(
            "SELECT id, image_path FROM inspections WHERE image_path IS NOT NULL"
        ).fetchall()
        conn.executemany(
            "UPDATE inspections SET image_path = ? WHERE id = ?",
            [(str(image_dir / Path(p).name), i) for i, p in rows],
        )
    log.info("Restored %s into %s", archive.name, db_path)
    return {**result, "previous_files": kept}


class BackupScheduler:
    """Daemon thread that runs the nightly backup and catches up after downtime."""

    def __init__(
        self,
        manager: BackupManager,
        at: time,
        timezone: str,
        check_interval: float = 60.0,
    ) -> None:
        self.manager = manager
        self.at = at
        self.timezone = timezone
        self.check_interval = check_interval
        self._stop = threading.Event()
        self._thread: threading.Thread | None = None

    @property
    def running(self) -> bool:
        return self._thread is not None and self._thread.is_alive()

    def next_run(self) -> datetime:
        return next_run(self.manager.clock(), self.manager.latest_time(), self.at, self.timezone)

    def run_pending(self) -> dict | None:
        """Make a backup if one is due. Errors are logged and kept in ``last_error``."""
        now = self.manager.clock()
        if not backup_due(now, self.manager.latest_time(), self.at, self.timezone):
            return None
        try:
            return self.manager.create()
        except BackupInProgress:
            return None
        except Exception:
            log.exception("Scheduled backup failed")
            return None

    def start(self) -> None:
        if self.running:
            return
        self._stop.clear()
        self._thread = threading.Thread(target=self._loop, name="backup", daemon=True)
        self._thread.start()
        log.info(
            "Nightly backups at %s %s into %s", self.at, self.timezone, self.manager.backup_dir
        )

    def stop(self) -> None:
        self._stop.set()

    def _loop(self) -> None:
        while not self._stop.is_set():
            self.run_pending()
            self._stop.wait(self.check_interval)


# --------------------------------------------------------------------------- CLI


def main(argv: list[str] | None = None) -> int:
    from .config import Config, backup_dir_for

    parser = argparse.ArgumentParser(prog="python -m ceraflaw.backup", description=__doc__)
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("list", help="list backups in CERAFLAW_BACKUP_DIR")
    sub.add_parser("create", help="make a backup now")
    ver = sub.add_parser("verify", help="check a backup's checksums and database")
    ver.add_argument("backup", type=Path)
    res = sub.add_parser("restore", help="replace the database and images (backend stopped)")
    res.add_argument("backup", type=Path)
    res.add_argument("--yes", action="store_true", help="confirm the backend is stopped")
    args = parser.parse_args(argv)
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")

    config = Config()
    backup_dir = backup_dir_for(config)
    image_dir = Path(config.db_path).parent / "images"

    def resolve(path: Path) -> Path:
        return path if path.exists() else backup_dir / path.name

    if args.cmd == "verify":
        result = verify_archive(resolve(args.backup))
        sys.stdout.write(json.dumps(result, indent=2) + "\n")
        return 0 if result["ok"] else 1
    if args.cmd == "restore":
        if not args.yes:
            parser.error("stop the backend first, then pass --yes to restore")
        result = restore_archive(resolve(args.backup), Path(config.db_path), image_dir)
        sys.stdout.write(json.dumps(result, indent=2) + "\n")
        return 0

    manager = BackupManager(
        SqliteFile(config.db_path), image_dir, backup_dir, config.backup_retention_days
    )
    payload: Any = manager.create() if args.cmd == "create" else manager.list()
    sys.stdout.write(json.dumps(payload, indent=2) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
