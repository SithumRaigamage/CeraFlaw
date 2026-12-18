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
    line_crack_count     INTEGER NOT NULL DEFAULT 0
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
)


def _now() -> str:
    return datetime.now(UTC).isoformat(timespec="seconds")


class Database:
    def __init__(self, path: Path | str) -> None:
        self.path = str(path)
        if self.path != ":memory:":
            Path(self.path).parent.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._conn = sqlite3.connect(self.path, check_same_thread=False)
        self._conn.row_factory = sqlite3.Row
        self._conn.executescript(SCHEMA)

    def start_inspection(self, batch_id: str, tile_size: str) -> int:
        with self._lock, self._conn:
            cur = self._conn.execute(
                "INSERT INTO inspections (batch_id, tile_size, started_at) VALUES (?, ?, ?)",
                (batch_id, tile_size, _now()),
            )
            return int(cur.lastrowid)

    def finish_inspection(self, inspection_id: int, counts: dict[str, int]) -> None:
        with self._lock, self._conn:
            self._conn.execute(
                """UPDATE inspections SET ended_at = ?, edge_chipping_count = ?,
                   surface_defect_count = ?, line_crack_count = ? WHERE id = ?""",
                (
                    _now(),
                    counts.get("edge_chipping_count", 0),
                    counts.get("surface_defect_count", 0),
                    counts.get("line_crack_count", 0),
                    inspection_id,
                ),
            )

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
