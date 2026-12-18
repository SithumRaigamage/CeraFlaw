"""Background thread that reads the camera and runs the defect counter."""

from __future__ import annotations

import logging
import threading
from collections.abc import Callable

import cv2
import numpy as np

from .detector import DefectCounter

log = logging.getLogger(__name__)


class DetectionWorker:
    """Runs a :class:`DefectCounter` over a video source in a daemon thread."""

    def __init__(
        self,
        counter_factory: Callable[[], DefectCounter],
        source: int | str = 0,
        show_window: bool = False,
        capture_factory: Callable[[int | str], cv2.VideoCapture] = cv2.VideoCapture,
    ) -> None:
        self._counter_factory = counter_factory
        self._counter: DefectCounter | None = None
        self.source = source
        self.show_window = show_window
        self._capture_factory = capture_factory
        self._thread: threading.Thread | None = None
        self._stop = threading.Event()
        self._lock = threading.Lock()
        self._latest_jpeg: bytes | None = None
        self.error: str | None = None

    @property
    def running(self) -> bool:
        return self._thread is not None and self._thread.is_alive()

    @property
    def counts(self) -> dict[str, int]:
        if self._counter is None:
            return {"edge_chipping_count": 0, "surface_defect_count": 0, "line_crack_count": 0}
        return self._counter.counts

    @property
    def latest_jpeg(self) -> bytes | None:
        with self._lock:
            return self._latest_jpeg

    def start(self) -> None:
        if self.running:
            raise RuntimeError("Detection is already running")
        if self._counter is None:  # the model is loaded once, on first start
            self._counter = self._counter_factory()
        self._counter.reset()
        self.error = None
        self._stop.clear()
        self._thread = threading.Thread(target=self._run, name="detection", daemon=True)
        self._thread.start()

    def stop(self, timeout: float = 5.0) -> dict[str, int]:
        if not self.running:
            raise RuntimeError("Detection is not running")
        self._stop.set()
        assert self._thread is not None
        self._thread.join(timeout)
        return self.counts

    def _run(self) -> None:
        assert self._counter is not None
        cap = self._capture_factory(self.source)
        if not cap.isOpened():
            self.error = f"Could not open camera/video source {self.source!r}"
            log.error(self.error)
            return
        log.info("Detection started on source %r", self.source)
        try:
            while not self._stop.is_set():
                ok, frame = cap.read()
                if not ok:
                    log.info("Video source ended")
                    break
                annotated = self._counter.process_frame(frame)
                self._publish(annotated)
                if self.show_window:
                    cv2.imshow("CeraFlaw", annotated)
                    if cv2.waitKey(1) & 0xFF == 27:
                        break
        except Exception as exc:  # keep the server alive; surface the error via status
            self.error = str(exc)
            log.exception("Detection loop crashed")
        finally:
            cap.release()
            if self.show_window:
                cv2.destroyAllWindows()
            log.info("Detection stopped: %s", self.counts)

    def _publish(self, frame: np.ndarray) -> None:
        ok, buf = cv2.imencode(".jpg", frame)
        if ok:
            with self._lock:
                self._latest_jpeg = buf.tobytes()
