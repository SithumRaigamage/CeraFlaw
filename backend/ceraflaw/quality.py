"""Photo quality gate for spot-checks (rules V1, V6, V22, V25)."""

from __future__ import annotations

from dataclasses import asdict, dataclass

import cv2
import numpy as np

MIN_SIDE = 320
# Variance of the Laplacian, measured at up to BLUR_MAX_SIDE px on the long side.
# Calibrated on real phone photos of plain matte tiles (sharp: 25-67) against the
# same photos blurred (Gaussian sigma 3+ or 40 px motion blur: below 4). Plain tiles
# have little texture, so this must stay well under the values sharp, busy scenes give.
MIN_BLUR = 10.0
BLUR_MAX_SIDE = 2400
# The one-tile check runs on a copy at this long side, so a phone photo gives the
# same edge density as the small images the thresholds below were tuned on.
TILE_ANALYSIS_SIDE = 640
MIN_BRIGHTNESS = 30.0
# Glare is judged by clipped pixels (>= 250), not by the mean: white and cream glazes
# are bright all over yet keep detail (the bundled marble sample: mean 240, 7.6 %
# clipped). The mean limit only catches a frame that is almost uniformly white.
MAX_BRIGHTNESS = 250.0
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
    blur_score = round(float(cv2.Laplacian(_fit(gray, BLUR_MAX_SIDE), cv2.CV_64F).var()), 2)
    mean = round(float(gray.mean()), 2)
    if mean < MIN_BRIGHTNESS:
        return PhotoQuality(False, "Photo is too dark", blur_score, mean)
    saturated = float((gray >= 250).mean())
    if mean > MAX_BRIGHTNESS or saturated > MAX_SATURATED_FRACTION:
        return PhotoQuality(False, "Photo is over-exposed (glare)", blur_score, mean)
    if blur_score < MIN_BLUR:
        return PhotoQuality(False, "Photo is blurred (hold steady and retake)", blur_score, mean)

    small = _fit(gray, TILE_ANALYSIS_SIDE)
    edges = cv2.Canny(small, 50, 150)
    edges = cv2.dilate(edges, np.ones((5, 5), np.uint8), iterations=1)
    contours, _ = cv2.findContours(edges, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
    total = float(small.shape[0] * small.shape[1])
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


def _fit(gray: np.ndarray, max_side: int) -> np.ndarray:
    """Downscale so the long side is at most [max_side]; never upscale."""
    height, width = gray.shape[:2]
    scale = max_side / max(height, width)
    if scale >= 1:
        return gray
    size = (max(1, round(width * scale)), max(1, round(height * scale)))
    return cv2.resize(gray, size, interpolation=cv2.INTER_AREA)
