"""SQLite storage for inspection runs (production history).

Verdicts are computed by :mod:`ceraflaw.verdict`; this module only stores them, with the
thresholds, rule version and model that produced them (ADR 0010). Traceability fields
(operator, station, shift, batch ID, demo flag, soft delete) follow CF-2504 to CF-2508.
"""

from __future__ import annotations

import json
import sqlite3
import threading
from collections.abc import Mapping
from datetime import UTC, datetime, timedelta
from pathlib import Path
from typing import Any

from .alerts import AlertRules
from .batches import normalize_batch_id
from .verdict import COUNT_KEYS, FAIL, INCOMPLETE, PASS, REVIEW, Thresholds, line_run_verdict

RUNNING = "running"
COMPLETED = "completed"
INCOMPLETE_STATUS = "incomplete"
STATUSES = (RUNNING, COMPLETED, INCOMPLETE_STATUS)
RESTORE_DAYS = 30

SCHEMA = """
CREATE TABLE IF NOT EXISTS inspections (
    id                   INTEGER PRIMARY KEY AUTOINCREMENT,
    batch_id             TEXT    NOT NULL,
    tile_size            TEXT    NOT NULL,
    started_at           TEXT    NOT NULL,
    ended_at             TEXT,
    edge_chipping_count  INTEGER NOT NULL DEFAULT 0,
    surface_defect_count INTEGER NOT NULL DEFAULT 0,
    line_crack_count     INTEGER NOT NULL DEFAULT 0,
    source_type          TEXT    NOT NULL DEFAULT 'line',
    verdict              TEXT    NOT NULL DEFAULT 'INCOMPLETE'
);
CREATE TABLE IF NOT EXISTS settings (
    key        TEXT PRIMARY KEY,
    value      TEXT NOT NULL,
    updated_at TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS notes (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    title         TEXT NOT NULL,
    message       TEXT NOT NULL,
    author        TEXT,
    created_at    TEXT NOT NULL,
    batch_id      TEXT,
    inspection_id INTEGER,
    carry_over    INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS batch_corrections (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    inspection_id INTEGER,
    old_batch_id  TEXT,
    new_batch_id  TEXT,
    corrected_by  TEXT,
    reason        TEXT,
    corrected_at  TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS review_events (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    inspection_id INTEGER NOT NULL,
    action        TEXT NOT NULL,
    verdict       TEXT,
    reason        TEXT,
    actor         TEXT,
    created_at    TEXT NOT NULL
);
CREATE TABLE IF NOT EXISTS alerts (
    id              INTEGER PRIMARY KEY AUTOINCREMENT,
    rule            TEXT NOT NULL,
    severity        TEXT NOT NULL,
    message         TEXT NOT NULL,
    batch_id        TEXT,
    inspection_id   INTEGER,
    station         TEXT,
    created_at      TEXT NOT NULL,
    acknowledged_at TEXT,
    acknowledged_by TEXT,
    ack_comment     TEXT,
    resolved_at     TEXT
);
CREATE TABLE IF NOT EXISTS handoff_snapshots (
    id           INTEGER PRIMARY KEY AUTOINCREMENT,
    shift        TEXT NOT NULL,
    shift_date   TEXT NOT NULL,
    generated_at TEXT NOT NULL,
    summary      TEXT NOT NULL,
    UNIQUE (shift, shift_date)
);
"""

# columns added after v1.0, in the order they were introduced: (name, SQL type)
ADDED_COLUMNS: tuple[tuple[str, str], ...] = (
    ("source_type", "TEXT NOT NULL DEFAULT 'line'"),
    ("verdict", "TEXT NOT NULL DEFAULT 'PASS'"),
    ("status", "TEXT NOT NULL DEFAULT 'completed'"),
    ("ai_verdict", "TEXT"),
    ("final_verdict", "TEXT"),
    ("rule_version", "TEXT"),
    ("detection_conf", "REAL"),
    ("review_conf", "REAL"),
    ("fail_conf", "REAL"),
    ("model_name", "TEXT"),
    ("model_sha256", "TEXT"),
    ("resolved_by", "TEXT"),
    ("resolved_at", "TEXT"),
    ("resolution_reason", "TEXT"),
    ("operator", "TEXT"),
    ("station", "TEXT"),
    ("shift", "TEXT"),
    ("shift_date", "TEXT"),
    ("is_demo", "INTEGER NOT NULL DEFAULT 0"),
    ("image_path", "TEXT"),
    ("deleted_at", "TEXT"),
    ("deleted_by", "TEXT"),
    ("delete_reason", "TEXT"),
    ("taken_over_by", "TEXT"),
    ("taken_over_at", "TEXT"),
    ("retake_override_by", "TEXT"),
    ("retake_override_reason", "TEXT"),
)

COLUMNS = (
    "id",
    "batch_id",
    "tile_size",
    "started_at",
    "ended_at",
    "edge_chipping_count",
    "surface_defect_count",
    "line_crack_count",
    "source_type",
    "verdict",
    "status",
    "ai_verdict",
    "final_verdict",
    "rule_version",
    "detection_conf",
    "review_conf",
    "fail_conf",
    "model_name",
    "model_sha256",
    "resolved_by",
    "resolved_at",
    "resolution_reason",
    "operator",
    "station",
    "shift",
    "shift_date",
    "is_demo",
    "image_path",
    "deleted_at",
    "deleted_by",
    "delete_reason",
    "taken_over_by",
    "taken_over_at",
    "retake_override_by",
    "retake_override_reason",
)
PROVENANCE_KEYS = (
    "rule_version",
    "detection_conf",
    "review_conf",
    "fail_conf",
    "model_name",
    "model_sha256",
)
_SELECT = f"SELECT {', '.join(COLUMNS)} FROM inspections"
_PROD = "(deleted_at IS NULL AND is_demo = 0)"


def _now() -> str:
    return datetime.now(UTC).isoformat(timespec="seconds")


def _counts(counts: Mapping[str, int]) -> tuple[int, int, int]:
    return (
        int(counts.get("edge_chipping_count", 0)),
        int(counts.get("surface_defect_count", 0)),
        int(counts.get("line_crack_count", 0)),
    )


def _provenance(provenance: Mapping[str, Any] | None) -> list[Any]:
    provenance = provenance or {}
    return [provenance.get(k) for k in PROVENANCE_KEYS]


def _date_bound(value: str, *, upper: bool = False) -> str:
    """Turn a YYYY-MM-DD bound into an ISO UTC string. Raises ``ValueError``."""
    text = value.strip()
    if len(text) == 10:
        day = datetime.strptime(text, "%Y-%m-%d").replace(tzinfo=UTC)
        if upper:
            day += timedelta(days=1)
        return day.isoformat(timespec="seconds")
    parsed = datetime.fromisoformat(text.replace("Z", "+00:00"))
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=UTC)
    return parsed.astimezone(UTC).isoformat(timespec="seconds")


class Database:
    """One connection shared by all threads, serialised by a lock."""

    def __init__(self, path: Path | str) -> None:
        self.path = str(path)
        if self.path != ":memory:":
            Path(self.path).parent.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._conn = sqlite3.connect(self.path, check_same_thread=False, timeout=10)
        self._conn.row_factory = sqlite3.Row
        self._conn.create_function(
            "normalize_batch", 1, lambda value: normalize_batch_id(value), deterministic=True
        )
        if self.path != ":memory:":
            # readers (dashboard, exports) no longer block the writer, and vice versa
            self._conn.execute("PRAGMA journal_mode=WAL")
            self._conn.execute("PRAGMA synchronous=NORMAL")
        self._conn.executescript(SCHEMA)
        self._migrate()
        self.recovered_runs = self._recover_running()

    def _migrate(self) -> None:
        existing = {
            row["name"] for row in self._conn.execute("PRAGMA table_info(inspections)").fetchall()
        }
        with self._conn:
            for name, sql_type in ADDED_COLUMNS:
                if name not in existing:
                    self._conn.execute(f"ALTER TABLE inspections ADD COLUMN {name} {sql_type}")
            if "status" not in existing:
                # rows from before run status: unfinished runs were stored as PASS
                self._conn.execute(
                    """UPDATE inspections SET status = 'incomplete', verdict = 'INCOMPLETE'
                       WHERE ended_at IS NULL"""
                )
                self._conn.execute(
                    """UPDATE inspections SET ai_verdict = verdict, final_verdict = verdict
                       WHERE status = 'completed'"""
                )
            self._conn.execute(
                "CREATE INDEX IF NOT EXISTS idx_inspections_batch ON inspections(batch_id)"
            )
            self._conn.execute(
                "CREATE INDEX IF NOT EXISTS idx_inspections_verdict ON inspections(verdict)"
            )
            self._conn.execute(
                "CREATE INDEX IF NOT EXISTS idx_inspections_deleted ON inspections(deleted_at)"
            )
            self._conn.execute("CREATE INDEX IF NOT EXISTS idx_alerts_batch ON alerts(batch_id)")
            self._conn.execute(
                "CREATE INDEX IF NOT EXISTS idx_alerts_open ON alerts(resolved_at, acknowledged_at)"
            )

    def _recover_running(self) -> int:
        """Runs still marked running were cut off by a restart or crash (rule V12)."""
        with self._lock, self._conn:
            cur = self._conn.execute(
                """UPDATE inspections SET status = 'incomplete', verdict = 'INCOMPLETE'
                   WHERE status = 'running'"""
            )
            return cur.rowcount

    # ---- writes ----------------------------------------------------------

    def start_inspection(
        self,
        batch_id: str,
        tile_size: str,
        source_type: str = "line",
        provenance: Mapping[str, Any] | None = None,
        *,
        operator: str | None = None,
        station: str | None = None,
        shift: str | None = None,
        shift_date: str | None = None,
        is_demo: bool = False,
    ) -> int:
        """Store a started run with ``status = running`` and no verdict."""
        with self._lock, self._conn:
            cur = self._conn.execute(
                f"""INSERT INTO inspections (
                       batch_id, tile_size, started_at, source_type, verdict, status,
                       operator, station, shift, shift_date, is_demo,
                       {", ".join(PROVENANCE_KEYS)}
                   ) VALUES (?, ?, ?, ?, 'INCOMPLETE', 'running', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                (
                    normalize_batch_id(batch_id),
                    tile_size,
                    _now(),
                    source_type,
                    operator,
                    station,
                    shift,
                    shift_date,
                    int(is_demo),
                    *_provenance(provenance),
                ),
            )
            return int(cur.lastrowid)

    def checkpoint(self, inspection_id: int, counts: Mapping[str, int]) -> None:
        """Save counts so far, so a crash keeps them on the INCOMPLETE record."""
        with self._lock, self._conn:
            self._conn.execute(
                """UPDATE inspections SET edge_chipping_count = ?, surface_defect_count = ?,
                   line_crack_count = ? WHERE id = ? AND status = 'running'""",
                (*_counts(counts), inspection_id),
            )

    def finish_inspection(
        self,
        inspection_id: int,
        counts: Mapping[str, int],
        verdict: str | None = None,
        *,
        incomplete: bool = False,
    ) -> None:
        """Close a run. ``incomplete=True`` keeps the counts but gives no verdict."""
        if incomplete:
            status, stored, ai = INCOMPLETE_STATUS, INCOMPLETE, None
        else:
            ai = verdict or line_run_verdict(counts, Thresholds())
            status, stored = COMPLETED, ai
        with self._lock, self._conn:
            self._conn.execute(
                """UPDATE inspections SET ended_at = ?, edge_chipping_count = ?,
                   surface_defect_count = ?, line_crack_count = ?, verdict = ?, status = ?,
                   ai_verdict = ?, final_verdict = ? WHERE id = ?""",
                (_now(), *_counts(counts), stored, status, ai, ai, inspection_id),
            )

    def record_spot_check(
        self,
        batch_id: str,
        tile_size: str,
        counts: Mapping[str, int],
        verdict: str,
        provenance: Mapping[str, Any] | None = None,
        *,
        operator: str | None = None,
        station: str | None = None,
        shift: str | None = None,
        shift_date: str | None = None,
        is_demo: bool = False,
        image_path: str | None = None,
        retake_override_by: str | None = None,
        retake_override_reason: str | None = None,
    ) -> int:
        now = _now()
        with self._lock, self._conn:
            cur = self._conn.execute(
                f"""INSERT INTO inspections (
                       batch_id, tile_size, started_at, ended_at,
                       edge_chipping_count, surface_defect_count, line_crack_count,
                       source_type, verdict, status, ai_verdict, final_verdict,
                       operator, station, shift, shift_date, is_demo, image_path,
                       retake_override_by, retake_override_reason,
                       {", ".join(PROVENANCE_KEYS)}
                   ) VALUES (?, ?, ?, ?, ?, ?, ?, 'spot_check', ?, 'completed', ?, ?,
                             ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)""",
                (
                    normalize_batch_id(batch_id),
                    tile_size,
                    now,
                    now,
                    *_counts(counts),
                    verdict,
                    verdict,
                    verdict,
                    operator,
                    station,
                    shift,
                    shift_date,
                    int(is_demo),
                    image_path,
                    retake_override_by,
                    retake_override_reason,
                    *_provenance(provenance),
                ),
            )
            return int(cur.lastrowid)

    def set_image_path(self, inspection_id: int, image_path: str) -> None:
        with self._lock, self._conn:
            self._conn.execute(
                "UPDATE inspections SET image_path = ? WHERE id = ?", (image_path, inspection_id)
            )

    def resolve_review(
        self, inspection_id: int, verdict: str, reason: str, resolved_by: str
    ) -> dict:
        """Confirm a REVIEW as PASS or FAIL. ``ai_verdict`` is never changed (CF-2503)."""
        if verdict not in (PASS, FAIL):
            raise ValueError("verdict must be PASS or FAIL")
        with self._lock, self._conn:
            row = self._conn.execute(
                "SELECT ai_verdict, final_verdict, deleted_at FROM inspections WHERE id = ?",
                (inspection_id,),
            ).fetchone()
            if row is None:
                raise LookupError(f"Inspection {inspection_id} not found")
            if row["deleted_at"] is not None:
                raise ValueError("Cannot resolve a deleted inspection")
            if row["ai_verdict"] != REVIEW or row["final_verdict"] != REVIEW:
                raise ValueError("Only open REVIEW results can be resolved")
            self._conn.execute(
                """UPDATE inspections SET final_verdict = ?, verdict = ?, resolved_by = ?,
                   resolved_at = ?, resolution_reason = ? WHERE id = ?""",
                (verdict, verdict, resolved_by, _now(), reason, inspection_id),
            )
            self._log_review(inspection_id, "resolve", verdict, reason, resolved_by)
        result = self.get_inspection(inspection_id)
        assert result is not None
        return result

    def reopen_review(self, inspection_id: int, reason: str, reopened_by: str) -> dict:
        """Reopen a resolved REVIEW (rule V21). Nothing is deleted; the event is logged."""
        with self._lock, self._conn:
            row = self._conn.execute(
                "SELECT ai_verdict, resolved_by, deleted_at FROM inspections WHERE id = ?",
                (inspection_id,),
            ).fetchone()
            if row is None:
                raise LookupError(f"Inspection {inspection_id} not found")
            if row["deleted_at"] is not None:
                raise ValueError("Cannot reopen a deleted inspection")
            if row["ai_verdict"] != REVIEW or row["resolved_by"] is None:
                raise ValueError("Only a resolved REVIEW can be reopened")
            self._conn.execute(
                """UPDATE inspections SET final_verdict = 'REVIEW', verdict = 'REVIEW',
                   resolved_by = NULL, resolved_at = NULL, resolution_reason = NULL
                   WHERE id = ?""",
                (inspection_id,),
            )
            self._log_review(inspection_id, "reopen", REVIEW, reason, reopened_by)
        result = self.get_inspection(inspection_id)
        assert result is not None
        return result

    def _log_review(
        self, inspection_id: int, action: str, verdict: str, reason: str, actor: str
    ) -> None:
        self._conn.execute(
            """INSERT INTO review_events
               (inspection_id, action, verdict, reason, actor, created_at)
               VALUES (?, ?, ?, ?, ?, ?)""",
            (inspection_id, action, verdict, reason, actor, _now()),
        )

    def delete_inspection(self, inspection_id: int, reason: str, deleted_by: str) -> dict:
        """Soft delete one record (CF-2508). Raises ``LookupError`` if missing."""
        with self._lock, self._conn:
            row = self._conn.execute(
                "SELECT deleted_at FROM inspections WHERE id = ?", (inspection_id,)
            ).fetchone()
            if row is None:
                raise LookupError(f"Inspection {inspection_id} not found")
            if row["deleted_at"] is not None:
                raise ValueError("Inspection is already deleted")
            self._conn.execute(
                """UPDATE inspections SET deleted_at = ?, deleted_by = ?, delete_reason = ?
                   WHERE id = ?""",
                (_now(), deleted_by, reason, inspection_id),
            )
        result = self.get_inspection(inspection_id)
        assert result is not None
        return result

    def restore_inspection(self, inspection_id: int) -> dict:
        """Restore a soft-deleted record within 30 days (CF-2508)."""
        with self._lock, self._conn:
            row = self._conn.execute(
                "SELECT deleted_at FROM inspections WHERE id = ?", (inspection_id,)
            ).fetchone()
            if row is None:
                raise LookupError(f"Inspection {inspection_id} not found")
            if row["deleted_at"] is None:
                raise ValueError("Inspection is not deleted")
            deleted = datetime.fromisoformat(row["deleted_at"])
            if deleted.tzinfo is None:
                deleted = deleted.replace(tzinfo=UTC)
            if datetime.now(UTC) - deleted > timedelta(days=RESTORE_DAYS):
                raise ValueError(f"Deleted items can only be restored within {RESTORE_DAYS} days")
            self._conn.execute(
                """UPDATE inspections SET deleted_at = NULL, deleted_by = NULL,
                   delete_reason = NULL WHERE id = ?""",
                (inspection_id,),
            )
        result = self.get_inspection(inspection_id)
        assert result is not None
        return result

    def purge_deleted(self) -> int:
        """Remove soft-deleted rows older than the restore window."""
        cutoff = (datetime.now(UTC) - timedelta(days=RESTORE_DAYS)).isoformat(timespec="seconds")
        with self._lock, self._conn:
            cur = self._conn.execute(
                "DELETE FROM inspections WHERE deleted_at IS NOT NULL AND deleted_at < ?",
                (cutoff,),
            )
            return cur.rowcount

    def set_demo(self, inspection_id: int, is_demo: bool) -> dict:
        """Mark or unmark an old record as demo data (rule V23)."""
        with self._lock, self._conn:
            cur = self._conn.execute(
                "UPDATE inspections SET is_demo = ? WHERE id = ?",
                (int(is_demo), inspection_id),
            )
            if cur.rowcount == 0:
                raise LookupError(f"Inspection {inspection_id} not found")
        result = self.get_inspection(inspection_id)
        assert result is not None
        return result

    def correct_batch(
        self, inspection_id: int, new_batch_id: str, corrected_by: str, reason: str | None
    ) -> dict:
        """Correct a batch ID and keep the old value and who changed it (rule B5)."""
        new_id = normalize_batch_id(new_batch_id)
        with self._lock, self._conn:
            row = self._conn.execute(
                "SELECT batch_id FROM inspections WHERE id = ?", (inspection_id,)
            ).fetchone()
            if row is None:
                raise LookupError(f"Inspection {inspection_id} not found")
            old_id = row["batch_id"]
            self._conn.execute(
                "UPDATE inspections SET batch_id = ? WHERE id = ?", (new_id, inspection_id)
            )
            self._conn.execute(
                """INSERT INTO batch_corrections
                   (inspection_id, old_batch_id, new_batch_id, corrected_by, reason, corrected_at)
                   VALUES (?, ?, ?, ?, ?, ?)""",
                (inspection_id, old_id, new_id, corrected_by, reason, _now()),
            )
        result = self.get_inspection(inspection_id)
        assert result is not None
        return result

    def merge_batches(self, source: str, target: str, corrected_by: str, reason: str | None) -> int:
        """Merge records whose normalised batch ID is ``source`` into ``target`` (B10)."""
        src, dst = normalize_batch_id(source), normalize_batch_id(target)
        if not src or not dst:
            raise ValueError("source and target batch IDs are required")
        if src == dst:
            raise ValueError("source and target batch IDs are the same")
        with self._lock, self._conn:
            rows = self._conn.execute(
                """SELECT id, batch_id FROM inspections
                   WHERE normalize_batch(batch_id) = ?""",
                (src,),
            ).fetchall()
            for row in rows:
                self._conn.execute(
                    "UPDATE inspections SET batch_id = ? WHERE id = ?", (dst, row["id"])
                )
                self._conn.execute(
                    """INSERT INTO batch_corrections
                       (inspection_id, old_batch_id, new_batch_id, corrected_by, reason,
                        corrected_at)
                       VALUES (?, ?, ?, ?, ?, ?)""",
                    (row["id"], row["batch_id"], dst, corrected_by, reason, _now()),
                )
            return len(rows)

    def takeover_inspection(self, inspection_id: int, operator: str) -> dict:
        """Hand a running inspection to a new operator at shift change (rule S1, V24)."""
        with self._lock, self._conn:
            row = self._conn.execute(
                "SELECT status, deleted_at FROM inspections WHERE id = ?", (inspection_id,)
            ).fetchone()
            if row is None:
                raise LookupError(f"Inspection {inspection_id} not found")
            if row["deleted_at"] is not None:
                raise ValueError("Cannot take over a deleted inspection")
            if row["status"] != RUNNING:
                raise ValueError("Only a running inspection can be taken over")
            self._conn.execute(
                """UPDATE inspections SET operator = ?, taken_over_by = ?, taken_over_at = ?
                   WHERE id = ?""",
                (operator, operator, _now(), inspection_id),
            )
        result = self.get_inspection(inspection_id)
        assert result is not None
        return result

    def add_note(
        self,
        title: str,
        message: str,
        *,
        author: str | None = None,
        batch_id: str | None = None,
        inspection_id: int | None = None,
        carry_over: bool = False,
    ) -> dict:
        with self._lock, self._conn:
            cur = self._conn.execute(
                """INSERT INTO notes
                   (title, message, author, created_at, batch_id, inspection_id, carry_over)
                   VALUES (?, ?, ?, ?, ?, ?, ?)""",
                (
                    title,
                    message,
                    author,
                    _now(),
                    normalize_batch_id(batch_id) if batch_id else None,
                    inspection_id,
                    int(carry_over),
                ),
            )
            row = self._conn.execute(
                "SELECT * FROM notes WHERE id = ?", (cur.lastrowid,)
            ).fetchone()
            return dict(row)

    def list_notes(
        self,
        *,
        batch_id: str | None = None,
        inspection_id: int | None = None,
        carry_over: bool | None = None,
    ) -> list[dict]:
        where: list[str] = []
        params: list[Any] = []
        if batch_id:
            where.append("normalize_batch(batch_id) = ?")
            params.append(normalize_batch_id(batch_id))
        if inspection_id is not None:
            where.append("inspection_id = ?")
            params.append(inspection_id)
        if carry_over is not None:
            where.append("carry_over = ?")
            params.append(int(carry_over))
        clause = f" WHERE {' AND '.join(where)}" if where else ""
        with self._lock:
            rows = self._conn.execute(
                f"SELECT * FROM notes{clause} ORDER BY id DESC", params
            ).fetchall()
        return [dict(r) for r in rows]

    def delete_note(self, note_id: int) -> None:
        with self._lock, self._conn:
            cur = self._conn.execute("DELETE FROM notes WHERE id = ?", (note_id,))
            if cur.rowcount == 0:
                raise LookupError(f"Note {note_id} not found")

    def clear(self) -> None:
        with self._lock, self._conn:
            self._conn.execute("DELETE FROM inspections")

    def backup_to(self, dest: Path | str) -> None:
        """Write a consistent copy of the database to ``dest`` (SQLite online backup).

        Holds the lock only while pages are copied, so writes wait briefly but never see
        a half-finished backup.
        """
        out = sqlite3.connect(str(dest))
        try:
            with self._lock:
                self._conn.backup(out)
        finally:
            out.close()

    # ---- reads -----------------------------------------------------------

    def get_inspection(self, inspection_id: int) -> dict | None:
        with self._lock:
            row = self._conn.execute(f"{_SELECT} WHERE id = ?", (inspection_id,)).fetchone()
        return dict(row) if row else None

    def summary(self, *, include_demo: bool = False) -> dict:
        """KPIs from final verdicts. Pass rate = PASS / (PASS + FAIL); open REVIEWs,
        incomplete and running runs are reported separately (CF-2503). Demo and deleted
        records are excluded unless ``include_demo`` is True."""
        clause = "WHERE deleted_at IS NULL" + ("" if include_demo else " AND is_demo = 0")
        with self._lock:
            totals = self._conn.execute(
                f"""SELECT COUNT(*) AS n,
                          COALESCE(SUM(edge_chipping_count), 0) AS edge,
                          COALESCE(SUM(surface_defect_count), 0) AS surface,
                          COALESCE(SUM(line_crack_count), 0) AS crack,
                          COALESCE(SUM(verdict = 'PASS'), 0) AS pass_n,
                          COALESCE(SUM(verdict = 'REVIEW'), 0) AS review_n,
                          COALESCE(SUM(verdict = 'FAIL'), 0) AS fail_n,
                          COALESCE(SUM(status = 'incomplete'), 0) AS incomplete_n,
                          COALESCE(SUM(status = 'running'), 0) AS running_n
                   FROM inspections {clause}"""
            ).fetchone()
            recent = self._conn.execute(f"{_SELECT} {clause} ORDER BY id DESC LIMIT 5").fetchall()
        counts_map = {
            "edge_chipping_count": int(totals["edge"]),
            "surface_defect_count": int(totals["surface"]),
            "line_crack_count": int(totals["crack"]),
        }
        total_defects = sum(counts_map.values())
        pass_count, fail_count = int(totals["pass_n"]), int(totals["fail_n"])
        decided = pass_count + fail_count
        top_defect = (
            max(counts_map.items(), key=lambda kv: kv[1])[0].replace("_count", "")
            if total_defects > 0
            else None
        )
        return {
            "total_inspections": int(totals["n"]),
            "total_defects": total_defects,
            "pass_count": pass_count,
            "review_count": int(totals["review_n"]),
            "fail_count": fail_count,
            "incomplete_count": int(totals["incomplete_n"]),
            "running_count": int(totals["running_n"]),
            "pass_rate": round(pass_count / decided * 100, 1) if decided else 100.0,
            "counts": counts_map,
            "top_defect": top_defect,
            "recent": [dict(r) for r in recent],
        }

    def list_inspections(
        self,
        limit: int = 500,
        offset: int = 0,
        verdict: str | None = None,
        status: str | None = None,
        batch_id: str | None = None,
        *,
        shift: str | None = None,
        shift_date: str | None = None,
        date_from: str | None = None,
        date_to: str | None = None,
        include_demo: bool = False,
        include_deleted: bool = False,
    ) -> list[dict]:
        where: list[str] = []
        params: list[Any] = []
        if not include_deleted:
            where.append("deleted_at IS NULL")
        if not include_demo:
            where.append("is_demo = 0")
        if verdict:
            where.append("verdict = ?")
            params.append(verdict)
        if status:
            where.append("status = ?")
            params.append(status)
        if batch_id:
            # B10: match old and new rows by their normalised ID, without rewriting them
            where.append("normalize_batch(batch_id) = ?")
            params.append(normalize_batch_id(batch_id))
        if shift:
            where.append("shift = ?")
            params.append(shift)
        if shift_date:
            where.append("shift_date = ?")
            params.append(shift_date)
        if date_from:
            where.append("started_at >= ?")
            params.append(_date_bound(date_from))
        if date_to:
            if len(date_to.strip()) == 10:
                where.append("started_at < ?")
                params.append(_date_bound(date_to, upper=True))
            else:
                where.append("started_at <= ?")
                params.append(_date_bound(date_to))
        clause = f" WHERE {' AND '.join(where)}" if where else ""
        with self._lock:
            rows = self._conn.execute(
                f"{_SELECT}{clause} ORDER BY id DESC LIMIT ? OFFSET ?",
                (*params, limit, offset),
            ).fetchall()
        return [dict(r) for r in rows]

    def batch_tile_sizes(self, batch_id: str) -> list[str]:
        with self._lock:
            rows = self._conn.execute(
                f"""SELECT DISTINCT tile_size FROM inspections
                    WHERE normalize_batch(batch_id) = ? AND {_PROD}""",
                (normalize_batch_id(batch_id),),
            ).fetchall()
        return sorted(row["tile_size"] for row in rows)

    def batch_summary(self, batch_id: str, *, include_demo: bool = False) -> dict:
        """One page for a batch: every production record, counts and one disposition."""
        norm = normalize_batch_id(batch_id)
        demo_clause = "" if include_demo else " AND is_demo = 0"
        with self._lock:
            rows = self._conn.execute(
                f"""{_SELECT} WHERE normalize_batch(batch_id) = ?
                    AND deleted_at IS NULL{demo_clause} ORDER BY id""",
                (norm,),
            ).fetchall()
            corrections = self._conn.execute(
                """SELECT * FROM batch_corrections
                   WHERE normalize_batch(new_batch_id) = ? OR normalize_batch(old_batch_id) = ?
                   ORDER BY id DESC""",
                (norm, norm),
            ).fetchall()
        records = [dict(r) for r in rows]
        verdict_counts = {PASS: 0, REVIEW: 0, FAIL: 0, INCOMPLETE: 0}
        for row in records:
            key = row["final_verdict"] or INCOMPLETE
            verdict_counts[key] = verdict_counts.get(key, 0) + 1
        open_reviews = [
            r for r in records if r["final_verdict"] == REVIEW and r["status"] == COMPLETED
        ]
        finals = {r["final_verdict"] for r in records if r["final_verdict"]}
        if not records:
            disposition = None
            message = "No production records"
        elif FAIL in finals:
            disposition, message = FAIL, None
        elif any(r["final_verdict"] == REVIEW for r in records):
            disposition, message = REVIEW, None
        elif any(r["status"] != COMPLETED for r in records):
            disposition, message = INCOMPLETE, None
        else:
            disposition, message = PASS, None

        def group(field: str) -> dict[str, dict]:
            result: dict[str, dict] = {}
            for row in records:
                key = row.get(field) or "unknown"
                entry = result.setdefault(key, {"records": 0, "verdicts": {}, "defects": 0})
                entry["records"] += 1
                key_v = row["final_verdict"] or INCOMPLETE
                entry["verdicts"][key_v] = entry["verdicts"].get(key_v, 0) + 1
                entry["defects"] += sum(int(row[c]) for c in COUNT_KEYS)
            return result

        return {
            "batch_id": norm,
            "disposition": disposition,
            "message": message,
            "records": records,
            "verdict_counts": verdict_counts,
            "open_reviews": [r["id"] for r in open_reviews],
            "tile_sizes": sorted({r["tile_size"] for r in records}),
            "by_station": group("station"),
            "by_shift": group("shift"),
            "by_day": {day: group for day, group in _group_by_day(records).items()},
            "corrections": [dict(c) for c in corrections],
        }

    # ---- settings --------------------------------------------------------

    def get_setting(self, key: str) -> Any | None:
        with self._lock:
            row = self._conn.execute("SELECT value FROM settings WHERE key = ?", (key,)).fetchone()
        return json.loads(row["value"]) if row else None

    def set_setting(self, key: str, value: Any) -> None:
        with self._lock, self._conn:
            self._conn.execute(
                """INSERT INTO settings (key, value, updated_at) VALUES (?, ?, ?)
                   ON CONFLICT(key) DO UPDATE SET value = excluded.value,
                   updated_at = excluded.updated_at""",
                (key, json.dumps(value), _now()),
            )

    def delete_setting(self, key: str) -> None:
        with self._lock, self._conn:
            self._conn.execute("DELETE FROM settings WHERE key = ?", (key,))

    # ---- handoff snapshots (CF-2506, rule S7) ---------------------------

    def save_handoff_snapshot(
        self, shift: str, shift_date: str, summary: Mapping[str, Any]
    ) -> bool:
        """Store the summary of one ended shift. Returns False if it was already saved."""
        with self._lock, self._conn:
            cur = self._conn.execute(
                """INSERT OR IGNORE INTO handoff_snapshots (shift, shift_date, generated_at, summary)
                   VALUES (?, ?, ?, ?)""",
                (shift, shift_date, _now(), json.dumps(summary)),
            )
            return cur.rowcount == 1

    def get_handoff_snapshot(self, shift: str, shift_date: str) -> dict | None:
        with self._lock:
            row = self._conn.execute(
                """SELECT shift, shift_date, generated_at, summary FROM handoff_snapshots
                   WHERE shift = ? AND shift_date = ?""",
                (shift, shift_date),
            ).fetchone()
        return _snapshot(row) if row else None

    def list_handoff_snapshots(self, limit: int = 30) -> list[dict]:
        """Saved shift summaries, newest shift first."""
        with self._lock:
            rows = self._conn.execute(
                """SELECT shift, shift_date, generated_at, summary FROM handoff_snapshots
                   ORDER BY shift_date DESC, id DESC LIMIT ?""",
                (max(1, limit),),
            ).fetchall()
        return [_snapshot(row) for row in rows]

    # ---- alerts (CF-1902, CF-1905) --------------------------------------

    def open_alert(
        self,
        rule: str,
        severity: str,
        message: str,
        *,
        batch_id: str | None = None,
        inspection_id: int | None = None,
        station: str | None = None,
    ) -> dict | None:
        """Create an alert if no unresolved alert already exists for the same key."""
        norm_batch = normalize_batch_id(batch_id) if batch_id else None
        with self._lock, self._conn:
            if inspection_id is not None and rule != "batch_fail_rate":
                existing = self._conn.execute(
                    "SELECT id FROM alerts WHERE rule = ? AND inspection_id = ? AND resolved_at IS NULL",
                    (rule, inspection_id),
                ).fetchone()
            elif norm_batch is not None:
                existing = self._conn.execute(
                    "SELECT id FROM alerts WHERE rule = ? AND batch_id = ? AND resolved_at IS NULL",
                    (rule, norm_batch),
                ).fetchone()
            else:
                existing = None
            if existing is not None:
                return None
            cur = self._conn.execute(
                """INSERT INTO alerts
                   (rule, severity, message, batch_id, inspection_id, station, created_at)
                   VALUES (?, ?, ?, ?, ?, ?, ?)""",
                (rule, severity, message, norm_batch, inspection_id, station, _now()),
            )
            row = self._conn.execute(
                "SELECT * FROM alerts WHERE id = ?", (cur.lastrowid,)
            ).fetchone()
            return dict(row)

    def resolve_alerts_for_batch(self, rule: str, batch_id: str) -> int:
        """Mark open alerts for ``(rule, batch_id)`` as resolved when rate recovers."""
        norm = normalize_batch_id(batch_id)
        with self._lock, self._conn:
            cur = self._conn.execute(
                """UPDATE alerts SET resolved_at = ?
                   WHERE rule = ? AND batch_id = ? AND resolved_at IS NULL""",
                (_now(), rule, norm),
            )
            return cur.rowcount

    def evaluate_batch_alerts(
        self, batch_id: str, rules: AlertRules, *, station: str | None = None
    ) -> list[dict]:
        """Check batch fail rate against ``rules``; open or resolve alert with hysteresis."""
        if not rules.enabled or not batch_id:
            return []
        norm = normalize_batch_id(batch_id)
        with self._lock:
            row = self._conn.execute(
                f"""SELECT
                        COALESCE(SUM(final_verdict = 'PASS'), 0) AS pass_n,
                        COALESCE(SUM(final_verdict = 'FAIL'), 0) AS fail_n
                    FROM inspections
                    WHERE normalize_batch(batch_id) = ? AND {_PROD}""",
                (norm,),
            ).fetchone()
        decided = int(row["pass_n"]) + int(row["fail_n"])
        fail_n = int(row["fail_n"])
        if decided < rules.batch_min_records:
            self.resolve_alerts_for_batch("batch_fail_rate", norm)
            return []
        fail_rate = (fail_n / decided) * 100.0
        if fail_rate >= rules.batch_fail_rate_pct:
            alert = self.open_alert(
                "batch_fail_rate",
                "critical",
                (
                    f"Batch {norm} fail rate {fail_rate:.1f}% ({fail_n}/{decided}) "
                    f"reached {rules.batch_fail_rate_pct:.1f}% threshold"
                ),
                batch_id=norm,
                station=station,
            )
            return [alert] if alert else []
        self.resolve_alerts_for_batch("batch_fail_rate", norm)
        return []

    def evaluate_inspection_alerts(self, inspection_id: int, rules: AlertRules) -> list[dict]:
        """Evaluate line-defect, crack, and batch-rate alerts for one inspection."""
        if not rules.enabled:
            return []
        row = self.get_inspection(inspection_id)
        if row is None or row.get("deleted_at") is not None or row.get("is_demo"):
            return []
        created: list[dict] = []
        total_defects = sum(int(row[k] or 0) for k in COUNT_KEYS)
        if row.get("source_type") == "line" and total_defects >= rules.line_defect_limit:
            alert = self.open_alert(
                "line_defect_limit",
                "critical",
                (
                    f"Line run #{inspection_id} ({row['batch_id']}) reached "
                    f"{total_defects} defects (limit {rules.line_defect_limit})"
                ),
                batch_id=row["batch_id"],
                inspection_id=inspection_id,
                station=row.get("station"),
            )
            if alert:
                created.append(alert)
        if rules.crack_alert and int(row.get("line_crack_count") or 0) > 0:
            alert = self.open_alert(
                "crack_detected",
                "warning",
                f"Line crack detected in inspection #{inspection_id} ({row['batch_id']})",
                batch_id=row["batch_id"],
                inspection_id=inspection_id,
                station=row.get("station"),
            )
            if alert:
                created.append(alert)
        if row.get("batch_id"):
            created.extend(
                self.evaluate_batch_alerts(row["batch_id"], rules, station=row.get("station"))
            )
        return created

    def list_alerts(
        self,
        *,
        acknowledged: bool | None = None,
        resolved: bool | None = None,
        batch_id: str | None = None,
        rule: str | None = None,
        severity: str | None = None,
        limit: int = 100,
        offset: int = 0,
    ) -> dict[str, Any]:
        where: list[str] = []
        params: list[Any] = []
        if acknowledged is True:
            where.append("acknowledged_at IS NOT NULL")
        elif acknowledged is False:
            where.append("acknowledged_at IS NULL")
        if resolved is True:
            where.append("resolved_at IS NOT NULL")
        elif resolved is False:
            where.append("resolved_at IS NULL")
        if batch_id:
            where.append("batch_id = ?")
            params.append(normalize_batch_id(batch_id))
        if rule:
            where.append("rule = ?")
            params.append(rule)
        if severity:
            where.append("severity = ?")
            params.append(severity)
        clause = f" WHERE {' AND '.join(where)}" if where else ""
        with self._lock:
            rows = self._conn.execute(
                f"SELECT * FROM alerts{clause} ORDER BY id DESC LIMIT ? OFFSET ?",
                (*params, limit, offset),
            ).fetchall()
            unack = self._conn.execute(
                "SELECT COUNT(*) AS n FROM alerts WHERE acknowledged_at IS NULL"
            ).fetchone()
        return {
            "alerts": [dict(r) for r in rows],
            "unacknowledged_count": int(unack["n"]),
        }

    def acknowledge_alert(
        self, alert_id: int, acknowledged_by: str, comment: str | None = None
    ) -> dict:
        with self._lock, self._conn:
            row = self._conn.execute(
                "SELECT acknowledged_at FROM alerts WHERE id = ?", (alert_id,)
            ).fetchone()
            if row is None:
                raise LookupError(f"Alert {alert_id} not found")
            if row["acknowledged_at"] is not None:
                raise ValueError("Alert is already acknowledged")
            self._conn.execute(
                """UPDATE alerts SET acknowledged_at = ?, acknowledged_by = ?, ack_comment = ?
                   WHERE id = ?""",
                (_now(), acknowledged_by, comment, alert_id),
            )
            updated = self._conn.execute(
                "SELECT * FROM alerts WHERE id = ?", (alert_id,)
            ).fetchone()
            return dict(updated)

    def close(self) -> None:
        self._conn.close()


def _group_by_day(records: list[dict]) -> dict[str, dict]:
    result: dict[str, dict] = {}
    for row in records:
        day = (row.get("started_at") or "")[:10] or "unknown"
        entry = result.setdefault(day, {"records": 0, "verdicts": {}, "defects": 0})
        entry["records"] += 1
        key_v = row["final_verdict"] or INCOMPLETE
        entry["verdicts"][key_v] = entry["verdicts"].get(key_v, 0) + 1
        entry["defects"] += sum(int(row[c]) for c in COUNT_KEYS)
    return result


def _snapshot(row: sqlite3.Row) -> dict:
    return {
        "shift": row["shift"],
        "shift_date": row["shift_date"],
        "generated_at": row["generated_at"],
        "summary": json.loads(row["summary"]),
    }
