"""Runtime configuration, read from environment variables."""

from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parent.parent


def _env(name: str, default: str) -> str:
    return os.environ.get(f"CERAFLAW_{name}", default)


def _camera_source(raw: str) -> int | str:
    """A camera index ("0") or a path/URL to a video file or stream."""
    return int(raw) if raw.isdigit() else raw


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
    confidence: float = field(default_factory=lambda: float(_env("CONFIDENCE", "0.25")))
    frame_width: int = 1024
    frame_height: int = 768
    # x position of the vertical counting line, and how close (px) a defect
    # centre must be to it to be counted
    line_x: int = field(default_factory=lambda: int(_env("LINE_X", "512")))
    line_offset: int = field(default_factory=lambda: int(_env("LINE_OFFSET", "15")))
    show_window: bool = field(default_factory=lambda: _env("SHOW_WINDOW", "0") == "1")
    log_level: str = field(default_factory=lambda: _env("LOG_LEVEL", "INFO"))
