"""Save each shift's handoff summary when the shift ends (CF-2506, rule S7).

The live ``GET /api/handoff`` is always rebuilt from stored records (S12). This module
also keeps a copy of the summary as it stood at the end of the shift, so the handoff
exists even if nobody opened the app, and later edits do not change what the next shift
was shown.
"""

from __future__ import annotations

import logging
import threading
from collections.abc import Callable
from datetime import UTC, datetime
from typing import Any

from .db import Database
from .shifts import Shift, previous_shift

log = logging.getLogger(__name__)

BuildSummary = Callable[[datetime], dict[str, Any]]
Clock = Callable[[], datetime]


def _utc_now() -> datetime:
    return datetime.now(UTC)


class HandoffScheduler:
    """Daemon thread that saves the summary of the shift that ended most recently.

    After downtime it saves the latest ended shift only; shifts missed while the
    backend was off are still available live from ``GET /api/handoff?at=...``.
    """

    def __init__(
        self,
        db: Database,
        build: BuildSummary,
        timezone: str,
        shifts: list[Shift],
        clock: Clock = _utc_now,
        check_interval: float = 60.0,
    ) -> None:
        self.db = db
        self.build = build
        self.timezone = timezone
        self.shifts = shifts
        self.clock = clock
        self.check_interval = check_interval
        self.last_error: str | None = None
        self._stop = threading.Event()
        self._thread: threading.Thread | None = None

    @property
    def running(self) -> bool:
        return self._thread is not None and self._thread.is_alive()

    def run_pending(self) -> dict | None:
        """Save the last ended shift's summary if it is not saved yet."""
        now = self.clock()
        try:
            shift, day = previous_shift(now, self.timezone, self.shifts)
            if self.db.get_handoff_snapshot(shift.name, day.isoformat()) is not None:
                return None
            summary = self.build(now)
            if not self.db.save_handoff_snapshot(shift.name, day.isoformat(), summary):
                return None
        except Exception as exc:  # keep the thread alive; the live handoff still works
            self.last_error = str(exc)
            log.exception("Saving the shift handoff failed")
            return None
        self.last_error = None
        log.info("Saved handoff for shift %s on %s", shift.name, day.isoformat())
        return self.db.get_handoff_snapshot(shift.name, day.isoformat())

    def start(self) -> None:
        if self.running:
            return
        self._stop.clear()
        self._thread = threading.Thread(target=self._loop, name="handoff", daemon=True)
        self._thread.start()

    def stop(self) -> None:
        self._stop.set()

    def _loop(self) -> None:
        while not self._stop.is_set():
            self.run_pending()
            self._stop.wait(self.check_interval)
