"""Simple centroid tracker that gives each detected defect a stable id."""

from __future__ import annotations

import math
from collections.abc import Iterable, Sequence

Box = Sequence[float]  # x1, y1, x2, y2


class Tracker:
    """Matches boxes to known objects by nearest centre.

    An object that is missed for up to ``max_missed`` consecutive frames keeps its id,
    so one dropped detection does not make the same defect count twice.
    """

    def __init__(self, max_distance: float = 35.0, max_missed: int = 3) -> None:
        self.max_distance = max_distance
        self.max_missed = max_missed
        self.center_points: dict[int, tuple[float, float]] = {}
        self.missed: dict[int, int] = {}
        self.id_count = 0

    def reset(self) -> None:
        self.center_points.clear()
        self.missed.clear()
        self.id_count = 0

    def update(self, boxes: Iterable[Box]) -> list[tuple[float, float, float, float, int]]:
        """Return ``(x1, y1, x2, y2, object_id)`` for every box, in input order."""
        tracked: list[tuple[float, float, float, float, int]] = []
        used: set[int] = set()
        for x1, y1, x2, y2 in boxes:
            cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
            match = None
            best = self.max_distance
            for object_id, (px, py) in self.center_points.items():
                if object_id in used:
                    continue
                dist = math.hypot(cx - px, cy - py)
                if dist < best:
                    match, best = object_id, dist
            if match is None:
                match = self.id_count
                self.id_count += 1
            used.add(match)
            self.center_points[match] = (cx, cy)
            self.missed[match] = 0
            tracked.append((x1, y1, x2, y2, match))

        for object_id in list(self.center_points):
            if object_id in used:
                continue
            self.missed[object_id] = self.missed.get(object_id, 0) + 1
            if self.missed[object_id] > self.max_missed:
                del self.center_points[object_id]
                del self.missed[object_id]
        return tracked
