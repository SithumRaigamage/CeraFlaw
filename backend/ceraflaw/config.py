"""Runtime configuration, read from environment variables."""

from __future__ import annotations

import os
import socket
from dataclasses import dataclass, field
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parent.parent


def _env(name: str, default: str) -> str:
    return os.environ.get(f"CERAFLAW_{name}", default)


def _camera_source(raw: str) -> int | str:
    """A camera index ("0") or a path/URL to a video file or stream."""
    return int(raw) if raw.isdigit() else raw


def _flag(name: str, default: str = "0") -> bool:
    return _env(name, default).strip().lower() in {"1", "true", "yes", "on"}


def backup_dir_for(config: Config) -> Path:
    """``CERAFLAW_BACKUP_DIR``, or ``backups/`` next to the database."""
    return Path(config.backup_dir) if config.backup_dir else Path(config.db_path).parent / "backups"


@dataclass(frozen=True)
class Config:
    host: str = field(default_factory=lambda: _env("HOST", "127.0.0.1"))
    port: int = field(default_factory=lambda: int(_env("PORT", "5000")))
    model_path: Path = field(
        default_factory=lambda: Path(_env("MODEL_PATH", str(BACKEND_DIR / "models" / "model_n.pt")))
    )
    classes_path: Path = field(
        default_factory=lambda: Path(
            _env("CLASSES_PATH", str(BACKEND_DIR / "models" / "classes.txt"))
        )
    )
    camera_source: int | str = field(default_factory=lambda: _camera_source(_env("CAMERA", "0")))
    db_path: Path = field(
        default_factory=lambda: Path(_env("DB_PATH", str(BACKEND_DIR / "data" / "ceraflaw.db")))
    )
    # verdict thresholds (ADR 0010): detection floor, REVIEW from review_conf,
    # FAIL from fail_conf; can be changed at runtime via /api/settings/thresholds
    confidence: float = field(default_factory=lambda: float(_env("CONFIDENCE", "0.25")))
    review_conf: float = field(default_factory=lambda: float(_env("REVIEW_CONF", "0.40")))
    fail_conf: float = field(default_factory=lambda: float(_env("FAIL_CONF", "0.60")))
    crack_always_fails: bool = field(default_factory=lambda: _flag("CRACK_ALWAYS_FAILS"))
    # interim line-run rule: a run FAILs once this many defects are counted
    run_fail_defects: int = field(default_factory=lambda: int(_env("RUN_FAIL_DEFECTS", "5")))
    # alert rules (CF-1902, CF-1905)
    alerts_enabled: bool = field(default_factory=lambda: _flag("ALERTS_ENABLED", "1"))
    batch_fail_rate_pct: float = field(
        default_factory=lambda: float(_env("BATCH_FAIL_RATE_PCT", "20.0"))
    )
    batch_min_records: int = field(default_factory=lambda: int(_env("BATCH_MIN_RECORDS", "5")))
    line_defect_limit: int = field(default_factory=lambda: int(_env("LINE_DEFECT_LIMIT", "5")))
    crack_alert: bool = field(default_factory=lambda: _flag("CRACK_ALERT", "1"))
    # largest accepted spot-check upload, in megabytes
    max_upload_mb: int = field(default_factory=lambda: int(_env("MAX_UPLOAD_MB", "20")))
    # traceability (CF-2504, CF-2505, CF-2509, CF-2508)
    station_name: str = field(
        default_factory=lambda: _env("STATION_NAME", socket.gethostname() or "station")
    )
    timezone: str = field(default_factory=lambda: _env("TIMEZONE", "UTC"))
    shifts: str = field(
        default_factory=lambda: _env("SHIFTS", "A=06:00-14:00,B=14:00-22:00,C=22:00-06:00")
    )
    batch_pattern: str = field(default_factory=lambda: _env("BATCH_PATTERN", ""))
    api_key: str = field(default_factory=lambda: _env("API_KEY", ""))
    # empty: only http(s)://localhost / 127.0.0.1 / [::1] on any port; "*" allows any origin
    cors_origins: str = field(default_factory=lambda: _env("CORS_ORIGINS", ""))
    # extra host names clients may use (Host header), comma-separated; localhost and IP
    # addresses always work; "*" turns the DNS-rebinding check off
    allowed_hosts: str = field(default_factory=lambda: _env("ALLOWED_HOSTS", ""))
    allow_purge: bool = field(default_factory=lambda: _flag("ALLOW_PURGE"))
    # backups (CF-2308): nightly at backup_time local time, kept backup_retention_days.
    # Point backup_dir at another disk or a network share to survive a disk failure.
    backup_enabled: bool = field(default_factory=lambda: _flag("BACKUP_ENABLED", "1"))
    backup_dir: str = field(default_factory=lambda: _env("BACKUP_DIR", ""))
    backup_time: str = field(default_factory=lambda: _env("BACKUP_TIME", "02:00"))
    backup_retention_days: int = field(
        default_factory=lambda: int(_env("BACKUP_RETENTION_DAYS", "30"))
    )
    frame_width: int = 1024
    frame_height: int = 768
    # x position of the vertical counting line, and how close (px) a defect
    # centre must be to it to be counted
    line_x: int = field(default_factory=lambda: int(_env("LINE_X", "512")))
    line_offset: int = field(default_factory=lambda: int(_env("LINE_OFFSET", "15")))
    show_window: bool = field(default_factory=lambda: _env("SHOW_WINDOW", "0") == "1")
    log_level: str = field(default_factory=lambda: _env("LOG_LEVEL", "INFO"))
