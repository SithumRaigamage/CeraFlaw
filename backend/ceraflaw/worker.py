"""Background thread that reads the camera and runs the defect counter."""

from __future__ import annotations

import logging
import threading
import time
from collections.abc import Callable

import cv2
import numpy as np

from .detector import DefectCounter

log = logging.getLogger(__name__)

ZERO_COUNTS = {"edge_chipping_count": 0, "surface_defect_count": 0, "line_crack_count": 0}
CAMERA_LOST = "Camera stopped sending frames"


LIVE_SCHEMES = ("rtsp", "rtsps", "rtmp", "http", "https", "udp", "tcp", "srt")


def is_live_source(source: int | str) -> bool:
    """A camera index or a network stream, as opposed to a recorded video file.

    ``file://`` URLs are recordings: they end, and must not be retried as a lost camera.
    """
    if isinstance(source, int):
        return True
    scheme, sep, _ = str(source).partition("://")
    return bool(sep) and scheme.lower() in LIVE_SCHEMES


ProgressFn = Callable[[dict[str, int]], None]


class DetectionWorker:
    """Runs a :class:`DefectCounter` over a video source in a daemon thread.

    Counts and the latest JPEG are published as snapshots under a lock after every
    frame, so API threads never read the counter while the detection thread mutates it.
    """

    def __init__(
        self,
        counter_factory: Callable[[], DefectCounter],
        source: int | str = 0,
        show_window: bool = False,
        capture_factory: Callable[[int | str], cv2.VideoCapture] = cv2.VideoCapture,
        max_preview_fps: float = 15.0,
        progress_interval: float = 5.0,
        max_read_failures: int = 25,
        retry_delay: float = 0.04,
    ) -> None:
        self._counter_factory = counter_factory
        self._counter: DefectCounter | None = None
        self.source = source
        self.show_window = show_window
        self._capture_factory = capture_factory
        self._thread: threading.Thread | None = None
        self._stop = threading.Event()
        self._lock = threading.Lock()
        self._frame_cond = threading.Condition(self._lock)
        self._latest_jpeg: bytes | None = None
        self._frame_id = 0
        self._counts: dict[str, int] = dict(ZERO_COUNTS)
        self._crack_confidences: list[float] = []
        self._preview_interval = 1.0 / max_preview_fps if max_preview_fps > 0 else 0.0
        self._last_preview = 0.0
        self._progress_interval = progress_interval
        # a live camera or stream may drop a frame now and then; only this many failed
        # reads in a row end the run, and then as an error (INCOMPLETE, rule V12)
        self._max_read_failures = max(1, max_read_failures)
        self._retry_delay = retry_delay
        self.on_progress: ProgressFn | None = None
        self._error: str | None = None
        self._frames_processed = 0

    @property
    def running(self) -> bool:
        return self._thread is not None and self._thread.is_alive()

    @property
    def frames_processed(self) -> int:
        """Number of frames inspected in the current run (rule V17)."""
        with self._lock:
            return self._frames_processed

    @property
    def error(self) -> str | None:
        with self._lock:
            return self._error

    @error.setter
    def error(self, value: str | None) -> None:
        with self._lock:
            self._error = value

    @property
    def counts(self) -> dict[str, int]:
        with self._lock:
            return dict(self._counts)

    @property
    def crack_confidences(self) -> list[float]:
        """Highest confidence of each counted crack in the current run."""
        with self._lock:
            return list(self._crack_confidences)

    @property
    def latest_jpeg(self) -> bytes | None:
        with self._lock:
            return self._latest_jpeg

    @property
    def frame_id(self) -> int:
        """Increments each time a new preview JPEG is published."""
        with self._lock:
            return self._frame_id

    def wait_for_frame(self, last_id: int, timeout: float = 0.5) -> tuple[int, bytes | None]:
        """Block until a frame newer than ``last_id`` is available, or ``timeout`` elapses."""
        with self._frame_cond:
            if (self._frame_id == last_id or self._latest_jpeg is None) and self.running:
                self._frame_cond.wait(timeout=timeout)
            return self._frame_id, self._latest_jpeg

    def start(self) -> None:
        if self.running:
            raise RuntimeError("Detection is already running")
        if self._counter is None:  # the model is loaded once, on first start
            self._counter = self._counter_factory()
        self._counter.reset()
        with self._lock:
            self._counts = dict(ZERO_COUNTS)
            self._crack_confidences = []
            self._latest_jpeg = None
            self._frames_processed = 0
            self._error = None
        self._stop.clear()
        self._thread = threading.Thread(target=self._run, name="detection", daemon=True)
        self._thread.start()

    def stop(self, timeout: float = 5.0) -> dict[str, int]:
        if not self.running:
            raise RuntimeError("Detection is not running")
        self._stop.set()
        assert self._thread is not None
        self._thread.join(timeout)
        if self._thread.is_alive():
            # a frame is stuck in inference or a camera read; the thread exits on its
            # own once that returns. Report what was counted so far.
            log.warning("Detection thread did not stop within %.1fs", timeout)
        return self.counts

    def _open_capture(self) -> cv2.VideoCapture:
        cap = self._capture_factory(self.source)
        if is_live_source(self.source):
            # live cameras and network streams: keep only the newest frame so slow inference does not
            # build up seconds of latency in the driver buffer
            try:
                cap.set(cv2.CAP_PROP_BUFFERSIZE, 1)
            except Exception:  # not every backend supports it
                pass
        return cap

    def _run(self) -> None:
        assert self._counter is not None
        cap = self._open_capture()
        if not cap.isOpened():
            self.error = f"Could not open camera/video source {self.source!r}"
            log.error(self.error)
            cap.release()
            return
        log.info("Detection started on source %r", self.source)
        last_progress = time.monotonic()
        live = is_live_source(self.source)
        failures = 0
        try:
            while not self._stop.is_set():
                ok, frame = cap.read()
                if not ok or frame is None:
                    if not live:
                        log.info("Video source ended")
                        break
                    # a live source never "ends": a dropped frame is retried, and a camera
                    # that stays silent is an error, so the run is saved INCOMPLETE, not
                    # as a finished run with a verdict on partial counts
                    failures += 1
                    if failures >= self._max_read_failures:
                        self.error = CAMERA_LOST
                        log.error("%s (%d failed reads)", CAMERA_LOST, failures)
                        break
                    self._stop.wait(self._retry_delay)
                    continue
                failures = 0
                annotated = self._counter.process_frame(frame)
                with self._lock:
                    self._frames_processed += 1
                self._snapshot(annotated)
                if self.show_window:
                    cv2.imshow("CeraFlaw", annotated)
                    if cv2.waitKey(1) & 0xFF == 27:
                        break
                now = time.monotonic()
                if self.on_progress and now - last_progress >= self._progress_interval:
                    last_progress = now
                    self._report_progress()
        except Exception as exc:  # keep the server alive; surface the error via status
            self.error = str(exc)
            log.exception("Detection loop crashed")
        finally:
            cap.release()
            if self.show_window:
                cv2.destroyAllWindows()
            with self._frame_cond:
                self._frame_cond.notify_all()
            log.info("Detection stopped: %s", self.counts)

    def _report_progress(self) -> None:
        assert self.on_progress is not None
        try:
            self.on_progress(self.counts)
        except Exception:
            log.exception("Progress callback failed")

    def _snapshot(self, frame: np.ndarray) -> None:
        assert self._counter is not None
        counts = self._counter.counts
        cracks = self._counter.counted_confidences("line_crack")
        jpeg = None
        now = time.monotonic()
        if now - self._last_preview >= self._preview_interval:
            # JPEG encoding is the main per-frame cost after inference; cap the rate
            ok, buf = cv2.imencode(".jpg", frame, [cv2.IMWRITE_JPEG_QUALITY, 80])
            if ok:
                jpeg = buf.tobytes()
                self._last_preview = now
        with self._frame_cond:
            self._counts = counts
            self._crack_confidences = cracks
            if jpeg is not None:
                self._latest_jpeg = jpeg
                self._frame_id += 1
                self._frame_cond.notify_all()
