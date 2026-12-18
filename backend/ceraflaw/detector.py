"""Defect detection and line-crossing counting for a single video stream."""

from __future__ import annotations

from collections.abc import Callable, Sequence
from dataclasses import dataclass, field
from typing import Any

import cv2
import numpy as np

from .tracker import Tracker

# Canonical defect types, matched against the model's class names.
DEFECT_TYPES: dict[str, str] = {
    "edge_chipping": "edge-chipping",
    "surface_defect": "surface-defect",
    "line_crack": "line/crack",
}
COLOURS = {
    "edge_chipping": (255, 0, 0),
    "surface_defect": (0, 255, 0),
    "line_crack": (0, 0, 255),
}

# (x1, y1, x2, y2, confidence, class_id)
Detection = tuple[float, float, float, float, float, int]
PredictFn = Callable[[np.ndarray], Sequence[Detection]]


def load_classes(path) -> list[str]:
    with open(path, encoding="utf-8") as fh:
        return [line.strip() for line in fh if line.strip()]


def yolo_predictor(model_path, confidence: float) -> PredictFn:
    """Wrap an Ultralytics YOLO model as a ``frame -> detections`` function."""
    from ultralytics import YOLO  # imported lazily: heavy, and not needed in tests

    model = YOLO(str(model_path))

    def predict(frame: np.ndarray) -> list[Detection]:
        result = model.predict(frame, conf=confidence, verbose=False)[0]
        return [tuple(row) for row in result.boxes.data.cpu().tolist()]  # type: ignore[misc]

    return predict


@dataclass
class DefectCounter:
    """Counts each tracked defect once, when its centre crosses the counting line."""

    predict: PredictFn
    class_names: list[str]
    line_x: int = 512
    line_offset: int = 15
    frame_size: tuple[int, int] = (1024, 768)
    trackers: dict[str, Tracker] = field(init=False)
    counted: dict[str, set[int]] = field(init=False)

    def __post_init__(self) -> None:
        self.trackers = {key: Tracker() for key in DEFECT_TYPES}
        self.counted = {key: set() for key in DEFECT_TYPES}

    def reset(self) -> None:
        for tracker in self.trackers.values():
            tracker.reset()
        for ids in self.counted.values():
            ids.clear()

    @property
    def counts(self) -> dict[str, int]:
        return {f"{key}_count": len(ids) for key, ids in self.counted.items()}

    def defect_type(self, class_id: int) -> str | None:
        if not 0 <= class_id < len(self.class_names):
            return None
        name = self.class_names[class_id]
        for key, label in DEFECT_TYPES.items():
            if label in name:
                return key
        return None

    def process_frame(self, frame: np.ndarray) -> np.ndarray:
        """Detect, track and count defects. Returns an annotated copy of the frame."""
        frame = cv2.resize(frame, self.frame_size)
        boxes: dict[str, list[tuple[float, float, float, float]]] = {k: [] for k in DEFECT_TYPES}
        for x1, y1, x2, y2, _conf, cls in self.predict(frame):
            key = self.defect_type(int(cls))
            if key:
                boxes[key].append((x1, y1, x2, y2))

        for key, tracker in self.trackers.items():
            for x1, y1, x2, y2, object_id in tracker.update(boxes[key]):
                cx, cy = int((x1 + x2) // 2), int((y1 + y2) // 2)
                p1, p2 = (int(x1), int(y1)), (int(x2), int(y2))
                cv2.rectangle(frame, p1, p2, COLOURS[key], 2)
                cv2.putText(
                    frame,
                    key.replace("_", " "),
                    (int(x1), int(y2)),
                    cv2.FONT_HERSHEY_SIMPLEX,
                    0.5,
                    (0, 0, 0),
                    1,
                    cv2.LINE_AA,
                )
                if abs(cx - self.line_x) < self.line_offset:
                    cv2.circle(frame, (cx, cy), 4, (0, 255, 0), -1)
                    self.counted[key].add(object_id)

        cv2.line(frame, (self.line_x, 0), (self.line_x, self.frame_size[1]), (0, 0, 255), 2)
        return frame


def detect_motion(frame: Any, prev_frame: Any, threshold: int = 30, min_area: float = 100) -> bool:
    """Return True when the two frames differ by a region larger than ``min_area`` px."""
    if frame is None or prev_frame is None:
        return False
    gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY) if frame.ndim == 3 else frame
    prev = cv2.cvtColor(prev_frame, cv2.COLOR_BGR2GRAY) if prev_frame.ndim == 3 else prev_frame
    _, binary = cv2.threshold(cv2.absdiff(prev, gray), threshold, 255, cv2.THRESH_BINARY)
    contours, _ = cv2.findContours(binary, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    return any(cv2.contourArea(c) > min_area for c in contours)
