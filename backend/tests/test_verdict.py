"""Every row of the ADR 0010 rules table, including exact boundary values."""

from __future__ import annotations

import pytest

from ceraflaw.verdict import (
    RULE_VERSION,
    Thresholds,
    line_run_verdict,
    merge_overlaps,
    severity,
    spot_check_verdict,
)

TH = Thresholds()  # detection 0.25, review 0.40, fail 0.60, run fail at 5


def d(kind: str, conf: float, x: float = 0) -> dict:
    return {"type": kind, "confidence": conf, "bbox": [x, 0, x + 50, 50]}


@pytest.mark.parametrize(
    ("detections", "expected"),
    [
        ([], "PASS"),
        # V2: FAIL from exactly fail_conf; REVIEW from exactly review_conf
        ([d("edge_chipping", 0.60)], "FAIL"),
        ([d("edge_chipping", 0.5999)], "REVIEW"),
        ([d("surface_defect", 0.40)], "REVIEW"),
        # V5: non-crack below review_conf does not affect the verdict
        ([d("surface_defect", 0.3999)], "PASS"),
        ([d("surface_defect", 0.30), d("edge_chipping", 0.30, x=200)], "PASS"),
        # V3: a crack from the detection threshold up is at least REVIEW
        ([d("line_crack", 0.25)], "REVIEW"),
        ([d("line_crack", 0.59)], "REVIEW"),
        ([d("line_crack", 0.60)], "FAIL"),
        # two or more detections at or above review_conf
        ([d("surface_defect", 0.40), d("edge_chipping", 0.45, x=200)], "FAIL"),
        ([d("line_crack", 0.30), d("edge_chipping", 0.45, x=200)], "REVIEW"),
    ],
)
def test_spot_check_rules(detections, expected):
    assert spot_check_verdict(detections, TH) == expected


def test_crack_always_fails_option():
    strict = Thresholds(crack_always_fails=True)
    assert spot_check_verdict([d("line_crack", 0.26)], strict) == "FAIL"
    assert line_run_verdict({"line_crack_count": 1}, strict) == "FAIL"


@pytest.mark.parametrize(
    ("counts", "cracks", "expected"),
    [
        ({}, (), "PASS"),
        ({"edge_chipping_count": 1}, (), "REVIEW"),  # C1: one chip is not a FAIL
        ({"edge_chipping_count": 4}, (), "REVIEW"),
        ({"edge_chipping_count": 3, "surface_defect_count": 2}, (), "FAIL"),  # D2 at 5
        ({"line_crack_count": 1}, (0.59,), "REVIEW"),
        ({"line_crack_count": 1}, (0.60,), "FAIL"),  # confirmed crack
    ],
)
def test_line_run_rules(counts, cracks, expected):
    assert line_run_verdict(counts, TH, cracks) == expected


def test_run_fail_defects_is_configurable():
    assert line_run_verdict({"edge_chipping_count": 2}, Thresholds(run_fail_defects=2)) == "FAIL"


def test_severity_uses_verdict_thresholds():
    assert severity(0.60, TH) == "high"
    assert severity(0.62, TH) == "high"  # C3: was "medium" with the old 0.65 cut
    assert severity(0.40, TH) == "medium"
    assert severity(0.39, TH) == "low"


def test_overlapping_boxes_merge_and_keep_higher_confidence():
    a = {"type": "edge_chipping", "confidence": 0.5, "bbox": [0, 0, 100, 100]}
    b = {"type": "surface_defect", "confidence": 0.7, "bbox": [5, 5, 100, 100]}
    far = {"type": "edge_chipping", "confidence": 0.3, "bbox": [300, 300, 350, 350]}
    merged = merge_overlaps([a, b, far])
    assert [m["confidence"] for m in merged] == [0.7, 0.3]


def test_touching_boxes_are_not_merged():
    a = {"type": "edge_chipping", "confidence": 0.5, "bbox": [0, 0, 100, 100]}
    b = {"type": "edge_chipping", "confidence": 0.5, "bbox": [60, 0, 160, 100]}  # IoU 0.25
    assert len(merge_overlaps([a, b])) == 2


@pytest.mark.parametrize(
    "changes",
    [
        {"review": 0.7},  # above fail
        {"detection": 0},
        {"fail": 1.5},
        {"run_fail_defects": 0},
        {"run_fail_defects": 2.5},
        {"crack_always_fails": "yes"},
        {"review": "0.5"},
        {"unknown": 1},
    ],
)
def test_invalid_updates_are_rejected(changes):
    with pytest.raises(ValueError):
        TH.updated(changes)


def test_valid_update_and_dict():
    th = TH.updated({"review": 0.5, "fail": 0.7, "run_fail_defects": 3})
    assert (th.review, th.fail, th.run_fail_defects) == (0.5, 0.7, 3)
    assert th.as_dict()["rule_version"] == RULE_VERSION
