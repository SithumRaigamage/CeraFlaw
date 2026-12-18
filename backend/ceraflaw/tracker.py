"""Simple centroid tracker that gives each detected defect a stable id."""

from __future__ import annotations

import math
from collections.abc import Iterable, Sequence

Box = Sequence[float]  # x1, y1, x2, y2


class Tracker:
    def __init__(self, max_distance: float = 35.0) -> None:
        self.max_distance = max_distance
        self.center_points: dict[int, tuple[float, float]] = {}
        self.id_count = 0

    def reset(self) -> None:
        self.center_points.clear()
        self.id_count = 0

    def update(self, boxes: Iterable[Box]) -> list[tuple[float, float, float, float, int]]:
        """Match boxes to known objects by centre distance.

        Returns ``(x1, y1, x2, y2, object_id)`` for every box. Objects not seen
        in this frame are forgotten.
        """
        tracked: list[tuple[float, float, float, float, int]] = []
        for x1, y1, x2, y2 in boxes:
            cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
            match = None
            for object_id, (px, py) in self.center_points.items():
                if math.hypot(cx - px, cy - py) < self.max_distance:
                    match = object_id
                    break
            if match is None:
                match = self.id_count
                self.id_count += 1
            self.center_points[match] = (cx, cy)
            tracked.append((x1, y1, x2, y2, match))

        seen = {t[4] for t in tracked}
        self.center_points = {k: v for k, v in self.center_points.items() if k in seen}
        return tracked
