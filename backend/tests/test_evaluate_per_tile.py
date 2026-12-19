"""Tests for scripts/evaluate_per_tile.py, using saved predictions (no model needed)."""

from __future__ import annotations

import json
from pathlib import Path

import cv2
import numpy as np
import pytest

from scripts import evaluate_per_tile as ept
from scripts.yolo_dataset import Box

CLASSES = ["edge-chipping", "surface-defect", "line/crack"]


def gt(cls, cx=0.5, cy=0.5, w=0.2, h=0.2):
    return Box(cls, cx, cy, w, h)


def pred(cls, conf, cx=0.5, cy=0.5, w=0.2, h=0.2):
    return Box(cls, cx, cy, w, h, conf)


def test_average_precision_perfect_and_half():
    assert ept.average_precision([(0.9, True), (0.8, True)], 2) == pytest.approx(1.0)
    # one hit then one miss, two GT: recall 0.5 at precision 1
    assert ept.average_precision([(0.9, True), (0.8, False)], 2) == pytest.approx(0.5)
    assert np.isnan(ept.average_precision([], 0))


def test_match_image_counts_each_gt_once():
    truth = [gt(1)]
    preds = [pred(1, 0.9), pred(1, 0.8)]  # duplicate detection of the same defect
    scored, n = ept.match_image(truth, preds, 1, 0.5)
    assert n == 1 and scored == [(0.9, True), (0.8, False)]


def test_wilson_interval_bounds():
    lo, hi = ept.wilson_interval(95, 100)
    assert 0.88 < lo < 0.95 < hi < 0.99
    assert ept.wilson_interval(0, 0) == (0.0, 0.0)


def test_tile_stats_groups_views_of_one_tile():
    results = [
        # tile A: crack visible only in view 2, caught there
        ept.ImageResult("A_v1", "A", [], []),
        ept.ImageResult("A_v2", "A", [gt(2)], [pred(2, 0.7)]),
        # tile B: chip missed (prediction too weak)
        ept.ImageResult("B_v1", "B", [gt(0)], [pred(0, 0.1)]),
        # tile C: clean, false alarm
        ept.ImageResult("C_v1", "C", [], [pred(1, 0.4)]),
        # tile D: clean, no alarm
        ept.ImageResult("D_v1", "D", [], []),
    ]
    s = ept.tile_stats(results, CLASSES, 0.25)
    assert (s.defect_tiles, s.caught, s.recall) == (2, 1, 0.5)
    assert (s.clean_tiles, s.false_rejects) == (2, 1)
    assert s.per_class["line/crack"] == (1, 1)
    assert s.per_class["edge-chipping"] == (1, 0)
    assert s.missed == ["B"]


def test_evaluate_recommends_highest_threshold_meeting_recall():
    results = [
        ept.ImageResult(f"t{i}", f"t{i}", [gt(1)], [pred(1, 0.3 + i * 0.01)]) for i in range(20)
    ]
    results.append(ept.ImageResult("clean", "clean", [], [pred(1, 0.2)]))
    ev = ept.evaluate(results, CLASSES, conf=0.25)
    assert ev.map50 == pytest.approx(1.0)
    assert ev.at_conf.recall == 1.0
    assert ev.recommended_threshold == 0.3
    assert ev.failures == []
    assert ev.to_dict()["passed"] is True


def test_evaluate_reports_failures():
    results = [
        ept.ImageResult("a", "a", [gt(0)], []),
        ept.ImageResult("b", "b", [gt(1)], [pred(1, 0.9)]),
    ]
    ev = ept.evaluate(results, CLASSES)
    assert ev.recommended_threshold is None
    assert any("mAP50" in f for f in ev.failures)
    assert any("edge-chipping tile recall" in f for f in ev.failures)


def _write(root: Path, split: str, name: str, label: str) -> None:
    for sub, ext, content in (("images", ".jpg", None), ("labels", ".txt", label)):
        path = root / sub / split / f"{name}{ext}"
        path.parent.mkdir(parents=True, exist_ok=True)
        if content is None:
            cv2.imwrite(str(path), np.full((64, 64, 3), 128, np.uint8))
        else:
            path.write_text(content)


def test_cli_with_saved_predictions(tmp_path):
    data, preds = tmp_path / "data", tmp_path / "preds"
    _write(data, "test", "T1_v1", "2 0.5 0.5 0.1 0.6")
    _write(data, "test", "T1_v2", "")
    _write(data, "test", "T2_v1", "1 0.3 0.3 0.1 0.1")
    _write(data, "test", "T3_v1", "")
    _write(data, "train", "T9_v1", "0 0.5 0.5 0.1 0.1")  # other split: ignored
    preds.mkdir()
    (preds / "T1_v1.txt").write_text("2 0.5 0.5 0.1 0.6 0.81\n")
    (preds / "T2_v1.txt").write_text("1 0.3 0.3 0.1 0.1 0.66\n")
    out = tmp_path / "eval.json"

    code = ept.main(
        [
            str(data),
            "--predictions",
            str(preds),
            "--group-regex",
            r"^(?P<tile>T\d+)_",
            "--json",
            str(out),
            "--fail-under",
        ]
    )

    payload = json.loads(out.read_text())
    assert code == 0
    assert payload["images"] == 4 and payload["tiles"] == 3
    assert payload["at_conf"]["tile_recall"] == 1.0
    assert payload["at_conf"]["false_reject_rate"] == 0.0
    assert payload["per_class_box"]["edge-chipping"]["ap50"] is None  # no GT in test split
    assert payload["passed"] is True


def test_cli_fail_under_exits_1(tmp_path):
    data, preds = tmp_path / "data", tmp_path / "preds"
    _write(data, "test", "a", "0 0.5 0.5 0.1 0.1")
    preds.mkdir()
    assert ept.main([str(data), "--predictions", str(preds), "--fail-under"]) == 1
    assert ept.main([str(data), "--predictions", str(preds)]) == 0


def test_parse_size_and_prepare_frame():
    import argparse

    assert ept.parse_size("2048x1536") == (2048, 1536)
    assert ept.parse_size("none") is None and ept.parse_size("") is None
    for bad in ("1024", "0x768", "axb"):
        with pytest.raises(argparse.ArgumentTypeError):
            ept.parse_size(bad)
    frame = np.zeros((1080, 1920, 3), np.uint8)
    assert ept.prepare_frame(frame, (1024, 768)).shape == (768, 1024, 3)
    assert ept.prepare_frame(frame, None) is frame


def test_cli_passes_frame_size_and_imgsz_to_the_model(tmp_path, monkeypatch):
    data = tmp_path / "data"
    _write(data, "test", "a", "")
    seen = {}

    def fake_predictions(model_path, images, frame_size, imgsz):
        seen.update(frame_size=frame_size, imgsz=imgsz)
        return {p: [] for p in images}

    monkeypatch.setattr(ept, "model_predictions", fake_predictions)
    ept.main([str(data), "--model", "best.pt", "--frame-size", "2048x1536", "--imgsz", "1024"])
    assert seen == {"frame_size": (2048, 1536), "imgsz": 1024}
    ept.main([str(data), "--model", "best.pt", "--no-resize"])
    assert seen == {"frame_size": None, "imgsz": None}
