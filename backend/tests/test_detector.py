import cv2
import pytest

from ceraflaw.detector import detect_motion

from .conftest import DATA


def det(cx, cls, half=10):
    return (cx - half, 300 - half, cx + half, 300 + half, 0.9, cls)


def test_defect_crossing_line_is_counted_once(make_counter, blank_frame):
    # an edge chip (class 0) moving right across the line at x=512
    frames = [[det(x, 0)] for x in (480, 495, 505, 510, 515, 530)]
    counter = make_counter(frames)
    for _ in frames:
        counter.process_frame(blank_frame)
    assert counter.counts == {
        "edge_chipping_count": 1,
        "surface_defect_count": 0,
        "line_crack_count": 0,
    }


def test_each_defect_type_is_counted_without_edge_chips(make_counter, blank_frame):
    # regression: surface and line defects used to be counted only when an
    # edge chip was in the same frame
    counter = make_counter([[det(510, 1), det(512, 2, half=5)]])
    counter.process_frame(blank_frame)
    assert counter.counts["surface_defect_count"] == 1
    assert counter.counts["line_crack_count"] == 1


def test_defect_away_from_line_is_not_counted(make_counter, blank_frame):
    counter = make_counter([[det(100, 0)], [det(900, 1)]])
    counter.process_frame(blank_frame)
    counter.process_frame(blank_frame)
    assert sum(counter.counts.values()) == 0


def test_unknown_class_ids_are_ignored(make_counter, blank_frame):
    counter = make_counter([[det(512, 7)]])
    counter.process_frame(blank_frame)
    assert sum(counter.counts.values()) == 0


def test_reset_zeroes_counts(make_counter, blank_frame):
    counter = make_counter([[det(512, 0)]])
    counter.process_frame(blank_frame)
    counter.reset()
    assert sum(counter.counts.values()) == 0


def test_frame_is_resized_and_annotated(make_counter):
    import numpy as np

    counter = make_counter([[]])
    out = counter.process_frame(np.zeros((100, 100, 3), dtype=np.uint8))
    assert out.shape == (768, 1024, 3)
    assert out[:, 512].any()  # counting line drawn


@pytest.mark.parametrize(
    ("a", "b", "expected"),
    [("frame0.jpg", "frame1.jpg", True), ("frame1.jpg", "frame1.jpg", False)],
)
def test_detect_motion(a, b, expected):
    assert detect_motion(cv2.imread(str(DATA / a)), cv2.imread(str(DATA / b))) is expected


def test_detect_motion_handles_missing_frames():
    assert detect_motion(None, None) is False


def test_detections_below_min_confidence_are_ignored(blank_frame):
    from ceraflaw.detector import DefectCounter

    from .conftest import CLASSES, ScriptedPredictor

    low = (502, 290, 522, 310, 0.2, 0)
    counter = DefectCounter(
        predict=ScriptedPredictor([[low]]), class_names=CLASSES, min_confidence=lambda: 0.25
    )
    counter.process_frame(blank_frame)
    assert sum(counter.counts.values()) == 0


def test_counted_crack_keeps_its_highest_confidence(blank_frame):
    from ceraflaw.detector import DefectCounter

    from .conftest import CLASSES, ScriptedPredictor

    frames = [[(495, 290, 515, 310, conf, 2)] for conf in (0.4, 0.7, 0.5)]
    counter = DefectCounter(predict=ScriptedPredictor(frames), class_names=CLASSES)
    for _ in frames:
        counter.process_frame(blank_frame)
    assert counter.counted_confidences("line_crack") == [0.7]
