"""Run the backend as a child of the desktop app (CF-1007, ADR 0015).

``--managed DIR`` keeps all data in DIR, listens on a free port, and reports it as one
JSON line on stdout::

    {"event": "ready", "url": "http://127.0.0.1:53124", "version": "1.1.0"}

The app holds this process's stdin open. When the app quits or crashes the pipe closes,
and the backend stops, so it can never keep the camera after the app is gone.
"""

from __future__ import annotations

import json
import logging
import sys
import threading
from collections.abc import Callable, MutableMapping
from logging.handlers import RotatingFileHandler
from pathlib import Path
from typing import IO, Any, BinaryIO

log = logging.getLogger(__name__)

SETTINGS_FILE = "station.env"
LOCK_FILE = "backend.lock"
EXIT_ALREADY_RUNNING = 3


def read_settings(path: Path) -> dict[str, str]:
    """``CERAFLAW_NAME=value`` lines from ``path``; other lines are reported and skipped."""
    if not path.is_file():
        return {}
    settings = {}
    for number, raw in enumerate(path.read_text(encoding="utf-8-sig").splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        name, sep, value = line.partition("=")
        name, value = name.strip(), value.strip()
        if not sep or not name.startswith("CERAFLAW_"):
            log.warning("%s line %d ignored: expected CERAFLAW_NAME=value", path.name, number)
            continue
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        settings[name] = value
    return settings


def prepare_environment(data_dir: Path, env: MutableMapping[str, str]) -> None:
    """Point every writable path at ``data_dir``. Values already in ``env`` win."""
    defaults = {
        "CERAFLAW_PORT": "0",
        "CERAFLAW_DB_PATH": str(data_dir / "ceraflaw.db"),
        # Ultralytics and Matplotlib write settings and caches; never try to install
        # packages into a bundled app.
        "YOLO_CONFIG_DIR": str(data_dir / "cache"),
        "MPLCONFIGDIR": str(data_dir / "cache"),
        "YOLO_AUTOINSTALL": "false",
    }
    for name, value in {**defaults, **read_settings(data_dir / SETTINGS_FILE)}.items():
        env.setdefault(name, value)
    (data_dir / "cache").mkdir(parents=True, exist_ok=True)


def acquire_lock(path: Path) -> IO[bytes] | None:
    """Lock ``path`` until the process ends, or None when another process holds it.

    Two backends on one database would mark each other's running inspections incomplete.
    The OS drops the lock when a process dies, so a crash never leaves it stuck.
    """
    handle = open(path, "a+b")  # held for the life of the process
    try:
        if sys.platform == "win32":
            import msvcrt

            handle.seek(0)
            msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            import fcntl

            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        handle.close()
        return None
    return handle


def announce(event: str, **details: Any) -> None:
    """Send one JSON line to the app."""
    sys.stdout.write(json.dumps({"event": event, **details}) + "\n")
    sys.stdout.flush()


def client_url(host: str, port: int) -> str:
    """The address the app on this computer should use for a server bound to ``host``."""
    if host in {"", "0.0.0.0", "::"}:
        host = "127.0.0.1"
    return f"http://[{host}]:{port}" if ":" in host else f"http://{host}:{port}"


def log_to_file(data_dir: Path, level: str) -> None:
    """Keep the last few megabytes of log next to the data, for support."""
    handler = RotatingFileHandler(
        data_dir / "backend.log", maxBytes=2_000_000, backupCount=2, encoding="utf-8"
    )
    handler.setFormatter(logging.Formatter("%(asctime)s %(levelname)s %(name)s: %(message)s"))
    logging.basicConfig(level=level.upper(), handlers=[handler], force=True)


def exit_with_parent(stdin: BinaryIO, on_exit: Callable[[], None]) -> threading.Thread:
    """Call ``on_exit`` once ``stdin`` reaches its end, which means the app is gone."""

    def watch() -> None:
        try:
            while stdin.read(1024):
                pass
        except (OSError, ValueError):  # a broken pipe also means the app is gone
            pass
        on_exit()

    thread = threading.Thread(target=watch, name="parent-watch", daemon=True)
    thread.start()
    return thread


def release_worker(worker: Any) -> None:
    """Save the latest counts and free the camera.

    The run is left as "running" on purpose: the next start marks it INCOMPLETE (V12),
    because nobody confirmed that it was finished.
    """
    try:
        if not worker.running:
            return
        counts = worker.stop()
        if worker.on_progress:
            worker.on_progress(counts)
    except Exception:
        log.exception("Could not stop the running inspection cleanly")
