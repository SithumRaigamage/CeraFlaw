"""CF-1007: the backend as a child of the desktop app."""

from __future__ import annotations

import io
import json
import os
import sqlite3
import subprocess
import sys
import urllib.request
from pathlib import Path

import pytest

from ceraflaw import managed

BACKEND = Path(__file__).resolve().parent.parent


def spawn(data_dir: Path) -> subprocess.Popen:
    env = {k: v for k, v in os.environ.items() if not k.startswith("CERAFLAW_")}
    return subprocess.Popen(
        [sys.executable, "-m", "ceraflaw", "--managed", str(data_dir)],
        cwd=BACKEND,
        env=env,
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        text=True,
    )


@pytest.fixture
def start(tmp_path):
    children = []

    def _start(data_dir: Path = tmp_path / "data") -> tuple[subprocess.Popen, dict]:
        child = spawn(data_dir)
        children.append(child)
        return child, json.loads(child.stdout.readline())

    yield _start
    for child in children:
        if child.poll() is None:
            child.kill()
        child.wait()
        child.stdin.close()
        child.stdout.close()


def get(url: str) -> dict:
    with urllib.request.urlopen(url, timeout=5) as response:
        return json.load(response)


def test_announces_a_working_address_and_keeps_data_in_the_folder(start, tmp_path):
    _, message = start()
    assert message["event"] == "ready"
    assert get(f"{message['url']}/api/health")["version"] == message["version"]
    assert (tmp_path / "data" / "ceraflaw.db").is_file()
    assert (tmp_path / "data" / "backend.log").is_file()


def test_stops_when_the_app_goes_away(start):
    child, _ = start()
    child.stdin.close()  # what the OS does when the app quits or crashes
    assert child.wait(timeout=10) == 0


def test_second_copy_on_the_same_data_is_refused_until_the_first_stops(start):
    first, _ = start()
    second, message = start()
    assert message == {"event": "already_running"}
    assert second.wait(timeout=10) == managed.EXIT_ALREADY_RUNNING
    first.stdin.close()
    first.wait(timeout=10)
    assert start()[1]["event"] == "ready"


def test_two_stations_can_run_side_by_side(start, tmp_path):
    assert start(tmp_path / "a")[1]["url"] != start(tmp_path / "b")[1]["url"]


def test_start_failure_is_reported(start, tmp_path):
    data = tmp_path / "data"
    data.mkdir()
    (data / managed.SETTINGS_FILE).write_text("CERAFLAW_FAIL_CONF=high\n", encoding="utf-8")
    child, message = start()
    assert message["event"] == "failed"
    assert "high" in message["error"]
    assert child.wait(timeout=10) == 1


def test_run_cut_off_by_quitting_is_incomplete(start, tmp_path):
    child, _ = start()
    child.stdin.close()
    child.wait(timeout=10)
    path = tmp_path / "data" / "ceraflaw.db"
    db = sqlite3.connect(path)
    columns = {row[1]: row for row in db.execute("PRAGMA table_info(inspections)")}
    values = {"batch_id": "B1", "tile_size": "60x60", "status": "running"}
    for name, row in columns.items():  # other required columns get a neutral value
        if row[3] and row[4] is None and not row[5] and name not in values:
            values[name] = "2026-12-31T00:00:00+00:00" if "at" in name else 0
    marks = ", ".join("?" * len(values))
    db.execute(
        f"INSERT INTO inspections ({', '.join(values)}) VALUES ({marks})", list(values.values())
    )
    db.commit()
    db.close()
    start()
    db = sqlite3.connect(path)
    assert db.execute("SELECT status FROM inspections").fetchone() == ("incomplete",)
    db.close()


def test_settings_file(tmp_path):
    path = tmp_path / "station.env"
    path.write_text(
        "\ufeff# camera on the glazing line\n\nCERAFLAW_CAMERA = 1\n"
        "CERAFLAW_STATION_NAME='Line 2'\nPATH=/evil\nnonsense\n",
        encoding="utf-8",
    )
    assert managed.read_settings(path) == {
        "CERAFLAW_CAMERA": "1",
        "CERAFLAW_STATION_NAME": "Line 2",
    }
    env = {"CERAFLAW_CAMERA": "2"}
    managed.prepare_environment(tmp_path, env)
    assert env["CERAFLAW_CAMERA"] == "2"  # the real environment wins
    assert env["CERAFLAW_STATION_NAME"] == "Line 2"
    assert env["CERAFLAW_PORT"] == "0"


@pytest.mark.parametrize(
    ("host", "url"),
    [
        ("127.0.0.1", "http://127.0.0.1:80"),
        ("0.0.0.0", "http://127.0.0.1:80"),
        ("192.168.1.20", "http://192.168.1.20:80"),
        ("::1", "http://[::1]:80"),
    ],
)
def test_client_url(host, url):
    assert managed.client_url(host, 80) == url


class FakeWorker:
    running = True

    def __init__(self, fail: bool = False) -> None:
        self.saved = None
        self.fail = fail
        self.on_progress = lambda counts: setattr(self, "saved", counts)

    def stop(self):
        if self.fail:
            raise RuntimeError("camera driver")
        self.running = False
        return {"line_crack_count": 2}


def test_release_worker_saves_the_last_counts():
    worker = FakeWorker()
    managed.release_worker(worker)
    assert not worker.running
    assert worker.saved == {"line_crack_count": 2}


def test_release_worker_never_blocks_the_exit():
    managed.release_worker(FakeWorker(fail=True))


def test_end_of_stdin_triggers_the_exit():
    called = []
    managed.exit_with_parent(io.BytesIO(b"ignored"), lambda: called.append(1)).join(5)
    assert called == [1]
