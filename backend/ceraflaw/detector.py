"""Defect detection and line-crossing counting for a single video stream."""

from __future__ import annotations

from collections.abc import Callable, Sequence
from dataclasses import dataclass, field
from typing import Any

import cv2
import numpy as np

from .tracker import Tracker
from .verdict import Thresholds, merge_overlaps, severity, spot_check_verdict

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


def yolo_predictor(model_path, confidence: float | Callable[[], float]) -> PredictFn:
    """Wrap an Ultralytics YOLO model as a ``frame -> detections`` function.

    ``confidence`` may be a callable so a threshold changed at runtime applies to the
    next frame without reloading the model.
    """
    from ultralytics import YOLO  # imported lazily: heavy, and not needed in tests

    model = YOLO(str(model_path))
    get_conf = confidence if callable(confidence) else (lambda: confidence)

    def predict(frame: np.ndarray) -> list[Detection]:
        result = model.predict(frame, conf=get_conf(), verbose=False)[0]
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
    # detections below this are ignored; a callable so runtime changes apply
    min_confidence: Callable[[], float] = lambda: 0.0
    trackers: dict[str, Tracker] = field(init=False)
    counted: dict[str, set[int]] = field(init=False)
    # highest confidence seen for each tracked object, by defect type
    max_conf: dict[str, dict[int, float]] = field(init=False)

    def __post_init__(self) -> None:
        self.trackers = {key: Tracker() for key in DEFECT_TYPES}
        self.counted = {key: set() for key in DEFECT_TYPES}
        self.max_conf = {key: {} for key in DEFECT_TYPES}

    def reset(self) -> None:
        for tracker in self.trackers.values():
            tracker.reset()
        for ids in self.counted.values():
            ids.clear()
        for confs in self.max_conf.values():
            confs.clear()

    def counted_confidences(self, key: str) -> list[float]:
        """Highest confidence of each counted object of one defect type."""
        return [self.max_conf[key].get(i, 0.0) for i in self.counted[key]]

    @property
    def counts(self) -> dict[str, int]:
        return {f"{key}_count": len(ids) for key, ids in self.counted.items()}

    def defect_type(self, class_id: int) -> str | None:
        return defect_type_for_class(class_id, self.class_names)

    def process_frame(self, frame: np.ndarray) -> np.ndarray:
        """Detect, track and count defects. Returns an annotated copy of the frame."""
        if frame is None or frame.size == 0:
            raise ValueError("Frame is empty")
        if (frame.shape[1], frame.shape[0]) != self.frame_size:
            frame = cv2.resize(frame, self.frame_size)
        else:
            frame = frame.copy()
        boxes: dict[str, list[tuple[float, float, float, float]]] = {k: [] for k in DEFECT_TYPES}
        confs: dict[str, list[float]] = {k: [] for k in DEFECT_TYPES}
        floor = self.min_confidence()
        for x1, y1, x2, y2, conf, cls in self.predict(frame):
            key = self.defect_type(int(cls))
            if key and float(conf) >= floor:
                boxes[key].append((x1, y1, x2, y2))
                confs[key].append(float(conf))

        for key, tracker in self.trackers.items():
            tracked = tracker.update(boxes[key])
            for (x1, y1, x2, y2, object_id), conf in zip(tracked, confs[key], strict=True):
                best = self.max_conf[key]
                best[object_id] = max(best.get(object_id, 0.0), conf)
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


def defect_type_for_class(class_id: int, class_names: list[str]) -> str | None:
    if not 0 <= class_id < len(class_names):
        return None
    name = class_names[class_id]
    for key, label in DEFECT_TYPES.items():
        if label in name:
            return key
    return None


def inspect_image(
    frame: np.ndarray,
    predict: PredictFn,
    class_names: list[str],
    frame_size: tuple[int, int] = (1024, 768),
    thresholds: Thresholds | None = None,
) -> tuple[np.ndarray, dict[str, Any]]:
    """Run single-image spot-check inspection and return (annotated_frame, report).

    The verdict comes from :mod:`ceraflaw.verdict`: overlapping boxes are merged first,
    and detections below the detection threshold are dropped.
    """
    if frame is None or frame.size == 0:
        raise ValueError("Frame is empty")
    th = thresholds or Thresholds()
    if (frame.shape[1], frame.shape[0]) != frame_size:
        resized = cv2.resize(frame, frame_size)
        annotated = resized.copy()
    else:
        resized = frame
        annotated = frame.copy()
    raw: list[dict[str, Any]] = []
    for x1, y1, x2, y2, conf, cls in predict(resized):
        key = defect_type_for_class(int(cls), class_names)
        confidence = round(float(conf), 4)
        if not key or confidence < th.detection:
            continue
        raw.append(
            {
                "type": key,
                "label": DEFECT_TYPES[key],
                "confidence": confidence,
                "severity": severity(confidence, th),
                "bbox": [
                    round(float(x1), 1),
                    round(float(y1), 1),
                    round(float(x2), 1),
                    round(float(y2), 1),
                ],
            }
        )

    detections = merge_overlaps(raw)
    counts: dict[str, int] = {f"{key}_count": 0 for key in DEFECT_TYPES}
    for det in detections:
        counts[f"{det['type']}_count"] += 1
        key = det["type"]
        x1, y1, x2, y2 = det["bbox"]
        color = COLOURS[key]
        p1, p2 = (int(x1), int(y1)), (int(x2), int(y2))
        cv2.rectangle(annotated, p1, p2, color, 3)
        label_text = f"{key.replace('_', ' ')} {int(det['confidence'] * 100)}%"
        cv2.rectangle(
            annotated,
            (p1[0], max(0, p1[1] - 24)),
            (min(frame_size[0], p1[0] + len(label_text) * 10 + 10), p1[1]),
            color,
            -1,
        )
        cv2.putText(
            annotated,
            label_text,
            (p1[0] + 4, max(16, p1[1] - 6)),
            cv2.FONT_HERSHEY_SIMPLEX,
            0.55,
            (255, 255, 255),
            2,
            cv2.LINE_AA,
        )

    return annotated, {
        "verdict": spot_check_verdict(detections, th),
        "counts": counts,
        "total_defects": sum(counts.values()),
        "detections": detections,
    }
