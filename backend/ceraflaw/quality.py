"""Photo quality gate for spot-checks (rules V1, V6, V22, V25)."""

from __future__ import annotations

from dataclasses import asdict, dataclass

import cv2
import numpy as np

MIN_SIDE = 320
MIN_BLUR = 80.0
MIN_BRIGHTNESS = 30.0
MAX_BRIGHTNESS = 235.0
MAX_SATURATED_FRACTION = 0.50
MIN_TILE_FRACTION = 0.25
MAX_TILES = 1
MIN_TEXTURE = 0.02


@dataclass(frozen=True)
class PhotoQuality:
    ok: bool
    reason: str | None = None
    blur_score: float = 0.0
    mean_brightness: float = 0.0
    tiles: int = 0

    def as_dict(self) -> dict:
        return asdict(self)


def assess_photo(frame: np.ndarray) -> PhotoQuality:
    """Check that a photo is sharp, well exposed and shows exactly one tile.

    The one-tile check is a heuristic: it finds large regions in the frame. A frame
    with no clear region is accepted only when it has enough texture to be a tile
    filling the whole photo.
    """
    if frame is None or frame.size == 0:
        return PhotoQuality(False, "Photo is empty or unreadable")
    height, width = frame.shape[:2]
    if min(height, width) < MIN_SIDE:
        return PhotoQuality(False, f"Photo is too small (minimum {MIN_SIDE} px per side)")

    gray = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY) if frame.ndim == 3 else frame
    blur_score = round(float(cv2.Laplacian(gray, cv2.CV_64F).var()), 2)
    mean = round(float(gray.mean()), 2)
    if mean < MIN_BRIGHTNESS:
        return PhotoQuality(False, "Photo is too dark", blur_score, mean)
    saturated = float((gray >= 250).mean())
    if mean > MAX_BRIGHTNESS or saturated > MAX_SATURATED_FRACTION:
        return PhotoQuality(False, "Photo is over-exposed (glare)", blur_score, mean)
    if blur_score < MIN_BLUR:
        return PhotoQuality(False, "Photo is blurred (hold steady and retake)", blur_score, mean)

    edges = cv2.Canny(gray, 50, 150)
    edges = cv2.dilate(edges, np.ones((5, 5), np.uint8), iterations=1)
    contours, _ = cv2.findContours(edges, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    total = float(height * width)
    large = [
        cv2.contourArea(c) for c in contours if cv2.contourArea(c) >= MIN_TILE_FRACTION * total
    ]
    tiles = len(large)
    if tiles == 0:
        texture = float((edges > 0).mean())
        if texture >= MIN_TEXTURE:
            tiles = 1  # a tile that fills the frame
        else:
            return PhotoQuality(False, "No tile found in photo", blur_score, mean, 0)
    if tiles > MAX_TILES:
        return PhotoQuality(
            False, "More than one tile in photo: use one tile per photo", blur_score, mean, tiles
        )
    return PhotoQuality(True, None, blur_score, mean, tiles)
