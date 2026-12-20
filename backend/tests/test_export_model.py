"""Tests for scripts/export_model.py (no Ultralytics or model needed)."""

from __future__ import annotations

import copy
import json
from pathlib import Path

import pytest

from scripts import export_model as ex

CLASSES = ["edge-chipping", "surface-defect", "line/crack"]


def test_coreml_yolo26_int8_is_nms_free():
    plan = ex.plan_export("coreml", "yolo26", "int8", 1024, "v2.1")
    assert plan.args == {"format": "coreml", "imgsz": 1024, "quantize": 8, "nms": False}
    assert plan.output_name == "ceraflaw-det-v2.1-int8.mlpackage"
    assert plan.command("best.pt") == (
        "yolo export model=best.pt format=coreml imgsz=1024 quantize=8 nms=False"
    )


def test_coreml_yolov8_embeds_nms_and_defaults_to_fp16():
    plan = ex.plan_export("coreml", "yolov8")
    assert plan.args["nms"] is True and plan.args["quantize"] == 16
    assert any("conf=0.001" in n for n in plan.notes)


def test_litert_never_passes_nms_and_int8_needs_calibration_data():
    fp32 = ex.plan_export("litert", "yolo26", "fp32", 640)
    assert "nms" not in fp32.args and "quantize" not in fp32.args
    assert fp32.output_name.endswith("-fp32.tflite")
    assert ex.plan_export("litert", "yolo26", "w8a32").args["quantize"] == "w8a32"
    with pytest.raises(ValueError, match="calibrate"):
        ex.plan_export("litert", "yolo26", "int8")
    int8 = ex.plan_export("litert", "yolo11", "int8", data=Path("ds.yaml"), fraction=200)
    assert int8.args["data"] == Path("ds.yaml") and int8.args["fraction"] == 200
    assert any("must run NMS" in n for n in int8.notes)


def test_plan_rejects_unknown_target_arch_and_precision():
    with pytest.raises(ValueError, match="unknown target"):
        ex.plan_export("tensorrt")
    with pytest.raises(ValueError, match="unknown arch"):
        ex.plan_export("coreml", "yolov5")
    with pytest.raises(ValueError, match="supports"):
        ex.plan_export("coreml", "yolo26", "w8a32")


def test_class_mismatch():
    assert (
        ex.class_mismatch({0: "edge-chipping", 1: "surface-defect", 2: "line/crack"}, CLASSES)
        is None
    )
    assert "2 classes" in ex.class_mismatch(["edge-chipping", "surface-defect"], CLASSES)
    assert "1: 'surface-defects'" in ex.class_mismatch(
        ["edge-chipping", "surface-defects", "line/crack"], CLASSES
    )


def test_sha256_path_covers_folders(tmp_path):
    pkg = tmp_path / "m.mlpackage"
    (pkg / "Data").mkdir(parents=True)
    (pkg / "Data" / "w.bin").write_bytes(b"abc")
    first = ex.sha256_path(pkg)
    (pkg / "Data" / "w.bin").write_bytes(b"abd")
    assert ex.sha256_path(pkg) != first
    f = tmp_path / "m.tflite"
    f.write_bytes(b"abc")
    assert ex.sha256_path(f) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"


def test_plan_cli_prints_command_notes_and_parity_steps(capsys):
    assert ex.main(["plan", "best.pt", "--target", "litert", "--precision", "w8a32"]) == 0
    out = capsys.readouterr().out
    assert "yolo export model=best.pt format=litert imgsz=1024 quantize=w8a32" in out
    assert "ceraflaw-det-dev-w8a32.tflite" in out
    assert "evaluate_per_tile.py" in out and "export_model.py parity" in out
    assert "project=runs/parity name=export exist_ok=True" in out


def evaluation(map50=0.85, caught=(20, 20, 20), tiles=20, frr=0.02) -> dict:
    return {
        "images": 200,
        "tiles": 100,
        "map50": map50,
        "at_conf": {
            "false_reject_rate": frr,
            "per_class_tile_recall": {
                name: {"tiles": tiles, "caught": c, "recall": c / tiles}
                for name, c in zip(CLASSES, caught, strict=True)
            },
        },
    }


def test_parity_passes_within_limits():
    lines, failures = ex.compare_parity(evaluation(), evaluation(0.845, (20, 19, 20), frr=0.025))
    assert failures == []
    assert any("surface-defect tile recall: 1.000 -> 0.950 (1 extra missed)" in ln for ln in lines)


def test_parity_fails_each_limit():
    source = evaluation(caught=(20, 20, 20))
    bad = evaluation(0.83, (17, 20, 18), frr=0.05)
    _, failures = ex.compare_parity(source, bad)
    text = "\n".join(failures)
    assert "mAP50 dropped 0.020" in text
    assert "edge-chipping tile recall 0.850 < 0.95" in text
    assert "edge-chipping: 3 extra missed tiles" in text
    assert "line/crack: 2 extra missed tiles" in text
    assert "false reject rate up 0.030" in text

    other = copy.deepcopy(source)
    other["images"] = 199
    assert any("not the same inputs" in f for f in ex.compare_parity(source, other)[1])


def test_parity_cli_exit_code(tmp_path):
    good, bad = tmp_path / "pt.json", tmp_path / "exp.json"
    good.write_text(json.dumps(evaluation()))
    bad.write_text(json.dumps(evaluation(0.70)))
    assert ex.main(["parity", str(good), str(good)]) == 0
    assert ex.main(["parity", str(good), str(bad)]) == 1
