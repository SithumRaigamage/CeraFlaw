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


class FlakyCapture:
    """A live camera that returns frames from a script: None means a failed read."""

    def __init__(self, script):
        self.script = list(script)
        self.props = {}

    def isOpened(self):
        return True

    def set(self, prop, value):
        self.props[prop] = value
        return True

    def read(self):
        if not self.script:
            return False, None
        frame = self.script.pop(0)
        return (frame is not None), frame

    def release(self):
        pass


def make_live_worker(script, **kwargs):
    capture = FlakyCapture(script)
    worker = DetectionWorker(
        lambda: DefectCounter(predict=ScriptedPredictor([]), class_names=CLASSES),
        source=0,
        capture_factory=lambda _source: capture,
        retry_delay=0,
        **kwargs,
    )
    return worker, capture


def test_live_camera_survives_dropped_frames(blank_frame):
    worker, capture = make_live_worker(
        [blank_frame, None, None, blank_frame, None, blank_frame], max_read_failures=3
    )
    worker.start()
    assert wait_until(lambda: not worker.running)
    # three frames inspected; the two short gaps did not end the run
    assert worker.frames_processed == 3
    # then the script runs dry: three failed reads in a row is a lost camera
    assert worker.error == "Camera stopped sending frames"
    assert capture.props.get(cv2.CAP_PROP_BUFFERSIZE) == 1


def test_lost_live_camera_is_an_error_not_a_finished_run(blank_frame):
    worker, _ = make_live_worker([blank_frame], max_read_failures=2)
    worker.start()
    assert wait_until(lambda: not worker.running)
    assert worker.error == "Camera stopped sending frames"


def test_network_streams_count_as_live_sources():
    from ceraflaw.worker import is_live_source

    assert is_live_source(0) and is_live_source("rtsp://cam/1") and is_live_source("http://x/v")
    assert not is_live_source("tests/data/sample.mp4")
    assert is_live_source("RTSP://cam/2") and is_live_source("udp://239.0.0.1:1234")


def test_file_urls_are_recordings_not_live_cameras():
    from ceraflaw.worker import is_live_source

    assert not is_live_source("file:///srv/clips/line3.mp4")
    assert not is_live_source("C:\\clips\\line3.mp4")
