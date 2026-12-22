"""The one verdict engine for spot-checks and line runs (ADR 0010).

Every PASS / REVIEW / FAIL in CeraFlaw comes from this module. ``detector.py`` and
``app.py`` call it; ``db.py`` only stores what it returns. Changing a rule means bumping
``RULE_VERSION`` and adding a test row in ``tests/test_verdict.py``.
"""

from __future__ import annotations

from collections.abc import Iterable, Mapping, Sequence
from dataclasses import asdict, dataclass, replace
from typing import Any

RULE_VERSION = "2026.12-2"

PASS = "PASS"
REVIEW = "REVIEW"
FAIL = "FAIL"
INCOMPLETE = "INCOMPLETE"
VERDICTS = (PASS, REVIEW, FAIL)

CRACK = "line_crack"
COUNT_KEYS = ("edge_chipping_count", "surface_defect_count", "line_crack_count")


@dataclass(frozen=True)
class Thresholds:
    """Confidence thresholds and run rules. Bounds: FAIL when ``c >= fail``."""

    detection: float = 0.25
    review: float = 0.40
    fail: float = 0.60
    crack_always_fails: bool = False
    run_fail_defects: int = 5

    def validate(self) -> Thresholds:
        if not 0.0 < self.detection <= self.review <= self.fail <= 1.0:
            raise ValueError(
                "thresholds must satisfy 0 < detection <= review <= fail <= 1 "
                f"(got detection={self.detection}, review={self.review}, fail={self.fail})"
            )
        if self.run_fail_defects < 1:
            raise ValueError("run_fail_defects must be at least 1")
        return self

    def updated(self, changes: Mapping[str, Any]) -> Thresholds:
        """Return a validated copy with ``changes`` applied. Raises ``ValueError``."""
        unknown = set(changes) - set(asdict(self))
        if unknown:
            raise ValueError(f"unknown setting(s): {', '.join(sorted(unknown))}")
        parsed: dict[str, Any] = {}
        for key, value in changes.items():
            if key == "crack_always_fails":
                if not isinstance(value, bool):
                    raise ValueError("crack_always_fails must be true or false")
                parsed[key] = value
            elif key == "run_fail_defects":
                if isinstance(value, bool) or not isinstance(value, int):
                    raise ValueError("run_fail_defects must be an integer")
                parsed[key] = value
            else:
                if isinstance(value, bool) or not isinstance(value, int | float):
                    raise ValueError(f"{key} must be a number between 0 and 1")
                parsed[key] = float(value)
        return replace(self, **parsed).validate()

    def as_dict(self) -> dict[str, Any]:
        return {**asdict(self), "rule_version": RULE_VERSION}


def severity(confidence: float, th: Thresholds) -> str:
    """Severity label on the same scale as the verdict (no separate 0.65 cut)."""
    if confidence >= th.fail:
        return "high"
    if confidence >= th.review:
        return "medium"
    return "low"


def iou(a: Sequence[float], b: Sequence[float]) -> float:
    ix1, iy1 = max(a[0], b[0]), max(a[1], b[1])
    ix2, iy2 = min(a[2], b[2]), min(a[3], b[3])
    inter = max(0.0, ix2 - ix1) * max(0.0, iy2 - iy1)
    if inter == 0.0:
        return 0.0
    area_a = (a[2] - a[0]) * (a[3] - a[1])
    area_b = (b[2] - b[0]) * (b[3] - b[1])
    return inter / (area_a + area_b - inter)


def _containment(a: Sequence[float], b: Sequence[float]) -> float:
    """Overlap area divided by the smaller box area (rule V20)."""
    ix1, iy1 = max(a[0], b[0]), max(a[1], b[1])
    ix2, iy2 = min(a[2], b[2]), min(a[3], b[3])
    inter = max(0.0, ix2 - ix1) * max(0.0, iy2 - iy1)
    if inter == 0.0:
        return 0.0
    area_a = (a[2] - a[0]) * (a[3] - a[1])
    area_b = (b[2] - b[0]) * (b[3] - b[1])
    smaller = min(area_a, area_b)
    return inter / smaller if smaller > 0 else 0.0


def _same_defect(a: Mapping[str, Any], b: Mapping[str, Any]) -> bool:
    # any class: strong overlap (IoU > 0.5, rule V4). Same class: lower overlap or
    # one box mostly inside the other (rule V20), so a split crack is counted once.
    if iou(a["bbox"], b["bbox"]) > 0.5:
        return True
    if a.get("type") != b.get("type"):
        return False
    return iou(a["bbox"], b["bbox"]) >= 0.3 or _containment(a["bbox"], b["bbox"]) >= 0.8


def merge_overlaps(detections: Iterable[dict], threshold: float = 0.5) -> list[dict]:
    """Merge boxes for the same defect, keeping the higher-confidence one"""
    kept: list[dict] = []
    for det in sorted(detections, key=lambda d: d["confidence"], reverse=True):
        if all(not _same_defect(det, k) for k in kept):
            kept.append(det)
    return kept


def _fails(det: Mapping[str, Any], th: Thresholds) -> bool:
    if det["confidence"] >= th.fail:
        return True
    return det["type"] == CRACK and th.crack_always_fails


def spot_check_verdict(detections: Sequence[Mapping[str, Any]], th: Thresholds) -> str:
    """Verdict for one photo of one tile.

    Detections must already be merged and at or above ``th.detection``.

    1. Any detection ``>= fail`` (or any crack with ``crack_always_fails``) -> FAIL.
    2. Two or more detections ``>= review`` -> FAIL.
    3. Any crack (from the detection threshold up) -> REVIEW.
    4. Any other detection ``>= review`` -> REVIEW.
    5. Otherwise PASS (non-crack detections below ``review`` are evidence only).
    """
    if any(_fails(d, th) for d in detections):
        return FAIL
    if sum(1 for d in detections if d["confidence"] >= th.review) >= 2:
        return FAIL
    if any(d["type"] == CRACK for d in detections):
        return REVIEW
    if any(d["confidence"] >= th.review for d in detections):
        return REVIEW
    return PASS


def line_run_verdict(
    counts: Mapping[str, int],
    th: Thresholds,
    crack_confidences: Iterable[float] = (),
) -> str:
    """Interim batch disposition for a line run (rule V11, until per-tile verdicts).

    PASS when nothing was counted; FAIL when the counted defects reach
    ``run_fail_defects`` or any counted crack is confirmed (``>= fail``, or any crack
    with ``crack_always_fails``); otherwise REVIEW.
    """
    total = sum(int(counts.get(k, 0)) for k in COUNT_KEYS)
    if total == 0:
        return PASS
    if total >= th.run_fail_defects:
        return FAIL
    if counts.get("line_crack_count", 0) > 0 and th.crack_always_fails:
        return FAIL
    if any(c >= th.fail for c in crack_confidences):
        return FAIL
    return REVIEW
