"""SQLite storage for inspection runs (production history).

Verdicts are computed by :mod:`ceraflaw.verdict`; this module only stores them, with the
thresholds, rule version and model that produced them (ADR 0010).
"""

from __future__ import annotations

import json
import sqlite3
import threading
from collections.abc import Mapping
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from .verdict import FAIL, INCOMPLETE, PASS, REVIEW, Thresholds, line_run_verdict

RUNNING = "running"
COMPLETED = "completed"
INCOMPLETE_STATUS = "incomplete"
STATUSES = (RUNNING, COMPLETED, INCOMPLETE_STATUS)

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


class Database:
    """One connection shared by all threads, serialised by a lock."""

    def __init__(self, path: Path | str) -> None:
        self.path = str(path)
        if self.path != ":memory:":
            Path(self.path).parent.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._conn = sqlite3.connect(self.path, check_same_thread=False, timeout=10)
        self._conn.row_factory = sqlite3.Row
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
    ) -> int:
        """Store a started run with ``status = running`` and no verdict."""
        with self._lock, self._conn:
            cur = self._conn.execute(
                f"""INSERT INTO inspections (
                       batch_id, tile_size, started_at, source_type, verdict, status,
                       {", ".join(PROVENANCE_KEYS)}
                   ) VALUES (?, ?, ?, ?, 'INCOMPLETE', 'running', ?, ?, ?, ?, ?, ?)""",
                (batch_id, tile_size, _now(), source_type, *_provenance(provenance)),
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
    ) -> int:
        now = _now()
        with self._lock, self._conn:
            cur = self._conn.execute(
                f"""INSERT INTO inspections (
                       batch_id, tile_size, started_at, ended_at,
                       edge_chipping_count, surface_defect_count, line_crack_count,
                       source_type, verdict, status, ai_verdict, final_verdict,
                       {", ".join(PROVENANCE_KEYS)}
                   ) VALUES (?, ?, ?, ?, ?, ?, ?, 'spot_check', ?, 'completed', ?, ?,
                             ?, ?, ?, ?, ?, ?)""",
                (
                    batch_id,
                    tile_size,
                    now,
                    now,
                    *_counts(counts),
                    verdict,
                    verdict,
                    verdict,
                    *_provenance(provenance),
                ),
            )
            return int(cur.lastrowid)

    def resolve_review(
        self, inspection_id: int, verdict: str, reason: str, resolved_by: str
    ) -> dict:
        """Confirm a REVIEW as PASS or FAIL. ``ai_verdict`` is never changed (CF-2503).

        Raises ``LookupError`` if the record does not exist and ``ValueError`` if it is
        not an open REVIEW.
        """
        if verdict not in (PASS, FAIL):
            raise ValueError("verdict must be PASS or FAIL")
        with self._lock, self._conn:
            row = self._conn.execute(
                "SELECT ai_verdict, final_verdict FROM inspections WHERE id = ?",
                (inspection_id,),
            ).fetchone()
            if row is None:
                raise LookupError(f"Inspection {inspection_id} not found")
            if row["ai_verdict"] != REVIEW or row["final_verdict"] != REVIEW:
                raise ValueError("Only open REVIEW results can be resolved")
            self._conn.execute(
                """UPDATE inspections SET final_verdict = ?, verdict = ?, resolved_by = ?,
                   resolved_at = ?, resolution_reason = ? WHERE id = ?""",
                (verdict, verdict, resolved_by, _now(), reason, inspection_id),
            )
        result = self.get_inspection(inspection_id)
        assert result is not None
        return result

    def clear(self) -> None:
        with self._lock, self._conn:
            self._conn.execute("DELETE FROM inspections")

    # ---- reads -----------------------------------------------------------

    def get_inspection(self, inspection_id: int) -> dict | None:
        with self._lock:
            row = self._conn.execute(f"{_SELECT} WHERE id = ?", (inspection_id,)).fetchone()
        return dict(row) if row else None

    def summary(self) -> dict:
        """KPIs from final verdicts. Pass rate = PASS / (PASS + FAIL); open REVIEWs,
        incomplete and running runs are reported separately (CF-2503)."""
        with self._lock:
            totals = self._conn.execute(
                """SELECT COUNT(*) AS n,
                          COALESCE(SUM(edge_chipping_count), 0) AS edge,
                          COALESCE(SUM(surface_defect_count), 0) AS surface,
                          COALESCE(SUM(line_crack_count), 0) AS crack,
                          COALESCE(SUM(verdict = 'PASS'), 0) AS pass_n,
                          COALESCE(SUM(verdict = 'REVIEW'), 0) AS review_n,
                          COALESCE(SUM(verdict = 'FAIL'), 0) AS fail_n,
                          COALESCE(SUM(status = 'incomplete'), 0) AS incomplete_n,
                          COALESCE(SUM(status = 'running'), 0) AS running_n
                   FROM inspections"""
            ).fetchone()
            recent = self._conn.execute(f"{_SELECT} ORDER BY id DESC LIMIT 5").fetchall()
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
    ) -> list[dict]:
        where: list[str] = []
        params: list[Any] = []
        if verdict:
            where.append("verdict = ?")
            params.append(verdict)
        if status:
            where.append("status = ?")
            params.append(status)
        if batch_id:
            where.append("batch_id = ?")
            params.append(batch_id)
        clause = f" WHERE {' AND '.join(where)}" if where else ""
        with self._lock:
            rows = self._conn.execute(
                f"{_SELECT}{clause} ORDER BY id DESC LIMIT ? OFFSET ?",
                (*params, limit, offset),
            ).fetchall()
        return [dict(r) for r in rows]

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

    def close(self) -> None:
        self._conn.close()
