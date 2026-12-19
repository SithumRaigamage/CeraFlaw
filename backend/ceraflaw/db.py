"""SQLite storage for inspection runs (production history)."""

from __future__ import annotations

import sqlite3
import threading
from datetime import UTC, datetime
from pathlib import Path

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
    verdict              TEXT    NOT NULL DEFAULT 'PASS'
);
"""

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
)


def _now() -> str:
    return datetime.now(UTC).isoformat(timespec="seconds")


def _compute_verdict(counts: dict[str, int]) -> str:
    total = (
        counts.get("edge_chipping_count", 0)
        + counts.get("surface_defect_count", 0)
        + counts.get("line_crack_count", 0)
    )
    return "PASS" if total == 0 else "FAIL"


class Database:
    def __init__(self, path: Path | str) -> None:
        self.path = str(path)
        if self.path != ":memory:":
            Path(self.path).parent.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._conn = sqlite3.connect(self.path, check_same_thread=False)
        self._conn.row_factory = sqlite3.Row
        self._conn.executescript(SCHEMA)
        self._migrate()

    def _migrate(self) -> None:
        existing = {
            row["name"] for row in self._conn.execute("PRAGMA table_info(inspections)").fetchall()
        }
        with self._conn:
            if "source_type" not in existing:
                self._conn.execute(
                    "ALTER TABLE inspections ADD COLUMN source_type TEXT NOT NULL DEFAULT 'line'"
                )
            if "verdict" not in existing:
                self._conn.execute(
                    "ALTER TABLE inspections ADD COLUMN verdict TEXT NOT NULL DEFAULT 'PASS'"
                )

    def start_inspection(self, batch_id: str, tile_size: str, source_type: str = "line") -> int:
        with self._lock, self._conn:
            cur = self._conn.execute(
                """INSERT INTO inspections (batch_id, tile_size, started_at, source_type)
                   VALUES (?, ?, ?, ?)""",
                (batch_id, tile_size, _now(), source_type),
            )
            return int(cur.lastrowid)

    def finish_inspection(self, inspection_id: int, counts: dict[str, int]) -> None:
        verdict = _compute_verdict(counts)
        with self._lock, self._conn:
            self._conn.execute(
                """UPDATE inspections SET ended_at = ?, edge_chipping_count = ?,
                   surface_defect_count = ?, line_crack_count = ?, verdict = ? WHERE id = ?""",
                (
                    _now(),
                    counts.get("edge_chipping_count", 0),
                    counts.get("surface_defect_count", 0),
                    counts.get("line_crack_count", 0),
                    verdict,
                    inspection_id,
                ),
            )

    def record_spot_check(
        self, batch_id: str, tile_size: str, counts: dict[str, int], verdict: str
    ) -> int:
        now = _now()
        with self._lock, self._conn:
            cur = self._conn.execute(
                """INSERT INTO inspections (
                       batch_id, tile_size, started_at, ended_at,
                       edge_chipping_count, surface_defect_count, line_crack_count,
                       source_type, verdict
                   ) VALUES (?, ?, ?, ?, ?, ?, ?, 'spot_check', ?)""",
                (
                    batch_id,
                    tile_size,
                    now,
                    now,
                    counts.get("edge_chipping_count", 0),
                    counts.get("surface_defect_count", 0),
                    counts.get("line_crack_count", 0),
                    verdict,
                ),
            )
            return int(cur.lastrowid)

    def summary(self) -> dict:
        with self._lock:
            rows = self._conn.execute(
                f"SELECT {', '.join(COLUMNS)} FROM inspections ORDER BY id DESC"
            ).fetchall()
        items = [dict(r) for r in rows]
        total_inspections = len(items)
        edge = sum(r["edge_chipping_count"] for r in items)
        surface = sum(r["surface_defect_count"] for r in items)
        crack = sum(r["line_crack_count"] for r in items)
        total_defects = edge + surface + crack
        pass_count = sum(1 for r in items if (r.get("verdict") or "PASS") == "PASS")
        fail_count = total_inspections - pass_count
        pass_rate = round((pass_count / total_inspections) * 100, 1) if total_inspections else 100.0
        counts_map = {
            "edge_chipping_count": edge,
            "surface_defect_count": surface,
            "line_crack_count": crack,
        }
        top_defect = (
            max(counts_map.items(), key=lambda kv: kv[1])[0].replace("_count", "")
            if total_defects > 0
            else None
        )
        return {
            "total_inspections": total_inspections,
            "total_defects": total_defects,
            "pass_count": pass_count,
            "fail_count": fail_count,
            "pass_rate": pass_rate,
            "counts": counts_map,
            "top_defect": top_defect,
            "recent": items[:5],
        }

    def list_inspections(self, limit: int = 500) -> list[dict]:
        with self._lock:
            rows = self._conn.execute(
                f"SELECT {', '.join(COLUMNS)} FROM inspections ORDER BY id DESC LIMIT ?",
                (limit,),
            ).fetchall()
        return [dict(r) for r in rows]

    def clear(self) -> None:
        with self._lock, self._conn:
            self._conn.execute("DELETE FROM inspections")

    def close(self) -> None:
        self._conn.close()
