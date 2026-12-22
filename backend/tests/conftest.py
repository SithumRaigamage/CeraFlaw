import base64
from pathlib import Path

import cv2
import numpy as np
import pytest

from ceraflaw.db import Database
from ceraflaw.detector import DefectCounter

DATA = Path(__file__).parent / "data"
CLASSES = ["edge-chipping", "surface-defect", "line/crack"]


def tile_image(width: int = 640, height: int = 480) -> np.ndarray:
    """A sharp, well-exposed photo of one tile that passes the quality gate."""
    rng = np.random.default_rng(7)
    frame = np.full((height, width, 3), 100, dtype=np.uint8)
    x1, y1, x2, y2 = width // 8, height // 10, width - width // 8, height - height // 10
    noise = rng.integers(-40, 41, (y2 - y1, x2 - x1, 3))
    frame[y1:y2, x1:x2] = np.clip(160 + noise, 0, 255).astype(np.uint8)
    return frame


def tile_jpeg_b64(width: int = 640, height: int = 480) -> str:
    ok, buf = cv2.imencode(".jpg", tile_image(width, height), [cv2.IMWRITE_JPEG_QUALITY, 95])
    assert ok
    return base64.b64encode(buf.tobytes()).decode("ascii")


def tile_jpeg_bytes(width: int = 640, height: int = 480) -> bytes:
    ok, buf = cv2.imencode(".jpg", tile_image(width, height), [cv2.IMWRITE_JPEG_QUALITY, 95])
    assert ok
    return buf.tobytes()


class ScriptedPredictor:
    """Returns a pre-set list of detections for each successive frame."""

    def __init__(self, frames):
        self.frames = list(frames)
        self.calls = 0

    def __call__(self, frame):
        result = self.frames[self.calls] if self.calls < len(self.frames) else []
        self.calls += 1
        return result


@pytest.fixture
def blank_frame():
    return np.zeros((768, 1024, 3), dtype=np.uint8)


@pytest.fixture
def make_counter():
    def _make(frames):
        return DefectCounter(predict=ScriptedPredictor(frames), class_names=CLASSES)

    return _make


@pytest.fixture
def db():
    database = Database(":memory:")
    yield database
    database.close()
