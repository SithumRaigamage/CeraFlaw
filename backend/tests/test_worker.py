import time

import cv2
import pytest

from ceraflaw.detector import DefectCounter
from ceraflaw.worker import DetectionWorker

from .conftest import CLASSES, DATA, ScriptedPredictor


def wait_until(cond, timeout=10.0):
    end = time.time() + timeout
    while time.time() < end:
        if cond():
            return True
        time.sleep(0.02)
    return False


def make_worker(source, frames=()):
    return DetectionWorker(
        lambda: DefectCounter(predict=ScriptedPredictor(frames), class_names=CLASSES),
        source=source,
    )


def test_runs_over_a_video_file_and_publishes_frames():
    # line crack sitting on the counting line in the first frame
    worker = make_worker(str(DATA / "sample.mp4"), [[(500, 290, 520, 310, 0.9, 2)]])
    worker.start()
    assert wait_until(lambda: worker.latest_jpeg is not None)
    assert wait_until(lambda: not worker.running)  # video ends by itself
    assert worker.counts["line_crack_count"] == 1
    assert worker.error is None


def test_cannot_start_twice():
    worker = make_worker(str(DATA / "sample.mp4"))
    worker.start()
    try:
        with pytest.raises(RuntimeError):
            worker.start()
    finally:
        if worker.running:
            worker.stop()


def test_stop_when_not_running_raises():
    with pytest.raises(RuntimeError):
        make_worker(0).stop()


def test_bad_source_reports_error():
    worker = make_worker("does-not-exist.mp4")
    worker.start()
    assert wait_until(lambda: not worker.running)
    assert "Could not open" in worker.error


class EndlessCapture:
    def __init__(self, *_):
        self.frame = cv2.imread(str(DATA / "frame0.jpg"))

    def isOpened(self):
        return True

    def read(self):
        time.sleep(0.01)
        return True, self.frame

    def release(self):
        pass


def test_stop_ends_a_live_stream():
    worker = DetectionWorker(
        lambda: DefectCounter(predict=ScriptedPredictor([]), class_names=CLASSES),
        capture_factory=EndlessCapture,
    )
    worker.start()
    assert wait_until(lambda: worker.latest_jpeg is not None)
    worker.stop()
    assert not worker.running


def test_progress_callback_receives_counts_and_preview_advances():
    seen = []
    worker = DetectionWorker(
        lambda: DefectCounter(
            predict=ScriptedPredictor([[(500, 290, 520, 310, 0.9, 0)]]), class_names=CLASSES
        ),
        capture_factory=EndlessCapture,
        progress_interval=0.0,
    )
    worker.on_progress = seen.append
    worker.start()
    try:
        assert wait_until(lambda: worker.frame_id >= 2)
        assert wait_until(lambda: len(seen) >= 2)
    finally:
        worker.stop()
    assert seen[-1]["edge_chipping_count"] == 1
    assert worker.counts["edge_chipping_count"] == 1


def test_counts_are_a_snapshot_copy():
    worker = make_worker(0)
    counts = worker.counts
    counts["edge_chipping_count"] = 99
    assert worker.counts["edge_chipping_count"] == 0
