"""Exposure rules of the photo quality gate (V1): glare is clipping, not a light glaze."""

from __future__ import annotations

from pathlib import Path

import numpy as np

from ceraflaw.app import create_app, decode_image_bytes
from ceraflaw.config import Config
from ceraflaw.quality import MAX_BRIGHTNESS, assess_photo
from tests.test_app import FakeWorker

SAMPLE_TILE = Path(__file__).resolve().parents[2] / "frontend" / "assets" / "marbletile.jpeg"


def light_tile(
    base: int, spread: int = 12, surround: int = 90, width: int = 640, height: int = 480
) -> np.ndarray:
    """A bright glazed tile filling most of the frame, with fine surface texture."""
    rng = np.random.default_rng(3)
    frame = np.full((height, width, 3), surround, dtype=np.uint8)
    x1, y1, x2, y2 = width // 8, height // 10, width - width // 8, height - height // 10
    noise = rng.integers(-spread, spread + 1, (y2 - y1, x2 - x1, 1))
    frame[y1:y2, x1:x2] = np.clip(base + noise, 0, 255).astype(np.uint8)
    return frame


def test_bundled_sample_tile_passes_the_gate():
    # the app's "Try Sample Tile" image: white marble, mean ~240, ~8 % clipped
    frame = decode_image_bytes(SAMPLE_TILE.read_bytes())
    quality = assess_photo(frame)
    assert quality.ok, quality.reason
    assert 235 < quality.mean_brightness < MAX_BRIGHTNESS


def test_white_glaze_with_little_clipping_is_not_glare():
    # white tile on a light bench: the old mean limit (235) refused this as glare
    frame = light_tile(base=232, spread=17, surround=242)
    assert float(frame.mean()) > 235
    assert float((frame >= 250).mean()) < 0.1
    quality = assess_photo(frame)
    assert quality.ok, quality.reason


def test_heavy_clipping_is_still_glare():
    frame = light_tile(base=252, spread=3)  # most of the frame burnt out
    quality = assess_photo(frame)
    assert not quality.ok
    assert quality.reason == "Photo is over-exposed (glare)"


def test_nearly_white_frame_is_over_exposed():
    frame = np.full((480, 640, 3), 251, dtype=np.uint8)
    frame[::2, ::2] = 249  # under the clipping level, but the photo is washed out
    quality = assess_photo(frame)
    assert not quality.ok
    assert quality.reason == "Photo is over-exposed (glare)"


def test_sample_tile_gets_a_verdict_through_the_api(db):
    app = create_app(Config(), worker=FakeWorker(), db=db, predictor=lambda _f: [])
    with SAMPLE_TILE.open("rb") as fh:
        r = app.test_client().post(
            "/api/inspect/image",
            data={"image": (fh, "marbletile.jpeg"), "operator": "QA", "save": "false"},
            content_type="multipart/form-data",
        )
    assert r.status_code == 200
    assert r.json["verdict"] == "PASS"  # was RETAKE ("over-exposed") before
