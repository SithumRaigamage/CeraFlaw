"""Check a bundled backend the way the desktop app uses it.

    python packaging/smoke_test.py dist/ceraflaw-backend/ceraflaw-backend

Starts it, runs a real photo through the real model, checks that a second copy is
refused, then closes stdin and expects it to stop. Uses only the standard library.
"""

from __future__ import annotations

import base64
import json
import os
import subprocess
import sys
import tempfile
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

PHOTO = Path(__file__).resolve().parents[2] / "frontend" / "assets" / "marbletile.jpeg"


def launch(exe: Path, data: Path) -> subprocess.Popen:
    env = {k: v for k, v in os.environ.items() if not k.startswith(("CERAFLAW_", "PYTHON"))}
    return subprocess.Popen(
        [str(exe), "--managed", str(data)],
        env=env,
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        text=True,
    )


def first_message(child: subprocess.Popen) -> dict:
    line = child.stdout.readline()
    if not line:
        raise SystemExit(f"FAIL: the backend exited with code {child.wait()} and said nothing")
    return json.loads(line)


def main() -> None:
    exe = Path(sys.argv[1]).resolve()
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        data = Path(tmp) / "station with spaces"
        started = time.monotonic()
        child = launch(exe, data)
        timer = threading.Timer(240, child.kill)
        timer.start()
        try:
            message = first_message(child)
            assert message["event"] == "ready", message
            print(f"ready in {time.monotonic() - started:.1f}s: {message}")

            body = {
                "image_base64": base64.b64encode(PHOTO.read_bytes()).decode(),
                "batch_id": "SMOKE",
                "operator": "Smoke test",
            }
            request = urllib.request.Request(
                f"{message['url']}/api/inspect/image",
                data=json.dumps(body).encode(),
                headers={"Content-Type": "application/json"},
            )
            started = time.monotonic()
            try:
                with urllib.request.urlopen(request, timeout=180) as response:
                    result = json.load(response)
            except urllib.error.HTTPError as exc:
                raise SystemExit(f"FAIL: {exc.code} {exc.read().decode()}") from exc
            assert result["verdict"] in {"PASS", "REVIEW", "FAIL"}, result
            print(f"verdict {result['verdict']} in {time.monotonic() - started:.1f}s")

            second = launch(exe, data)
            assert first_message(second)["event"] == "already_running"
            assert second.wait(30) == 3
            print("second copy refused")

            child.stdin.close()
            assert child.wait(20) == 0
            print("stopped with its parent")
        except BaseException:
            log = data / "backend.log"
            print(log.read_text(encoding="utf-8") if log.is_file() else "no backend.log")
            raise
        finally:
            timer.cancel()
            child.kill()


if __name__ == "__main__":
    main()
