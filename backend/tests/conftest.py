from pathlib import Path

import numpy as np
import pytest

from ceraflaw.db import Database
from ceraflaw.detector import DefectCounter

DATA = Path(__file__).parent / "data"
CLASSES = ["edge-chipping", "surface-defect", "line/crack"]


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
