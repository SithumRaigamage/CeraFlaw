import pytest


def test_inspection_lifecycle(db):
    iid = db.start_inspection("B-001", "60x60")
    db.finish_inspection(
        iid, {"edge_chipping_count": 2, "surface_defect_count": 1, "line_crack_count": 0}
    )
    [row] = db.list_inspections()
    assert row["batch_id"] == "B-001"
    assert row["tile_size"] == "60x60"
    assert row["edge_chipping_count"] == 2
    assert row["ended_at"] is not None


def test_history_is_newest_first_and_clearable(db):
    db.start_inspection("A", "30x30")
    db.start_inspection("B", "30x30")
    assert [r["batch_id"] for r in db.list_inspections()] == ["B", "A"]
    db.clear()
    assert db.list_inspections() == []


import sqlite3  # noqa: E402

from ceraflaw.db import Database  # noqa: E402

V1_SCHEMA = """
CREATE TABLE inspections (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    batch_id TEXT NOT NULL, tile_size TEXT NOT NULL,
    started_at TEXT NOT NULL, ended_at TEXT,
    edge_chipping_count INTEGER NOT NULL DEFAULT 0,
    surface_defect_count INTEGER NOT NULL DEFAULT 0,
    line_crack_count INTEGER NOT NULL DEFAULT 0
);
INSERT INTO inspections (batch_id, tile_size, started_at, ended_at, edge_chipping_count)
VALUES ('DONE', '60x60', '2026-01-01T00:00:00+00:00', '2026-01-01T01:00:00+00:00', 2);
INSERT INTO inspections (batch_id, tile_size, started_at) VALUES ('CRASHED', '60x60',
'2026-01-02T00:00:00+00:00');
"""

ZERO = {"edge_chipping_count": 0, "surface_defect_count": 0, "line_crack_count": 0}


def test_upgrade_from_v1_marks_unfinished_runs_incomplete(tmp_path):
    path = tmp_path / "v1.db"
    with sqlite3.connect(path) as conn:
        conn.executescript(V1_SCHEMA)
    db = Database(path)
    rows = {r["batch_id"]: r for r in db.list_inspections()}
    assert rows["CRASHED"]["status"] == "incomplete"
    assert rows["CRASHED"]["verdict"] == "INCOMPLETE"
    assert rows["DONE"]["status"] == "completed"
    assert rows["DONE"]["ai_verdict"] == rows["DONE"]["verdict"]
    db.close()
    Database(path).close()  # migrating twice is a no-op


def test_started_run_has_no_verdict_and_restart_marks_it_incomplete(tmp_path):
    path = tmp_path / "c.db"
    db = Database(path)
    iid = db.start_inspection("B1", "60x60", provenance={"model_name": "m.pt"})
    db.checkpoint(iid, {**ZERO, "surface_defect_count": 3})
    row = db.get_inspection(iid)
    assert (row["status"], row["verdict"], row["ai_verdict"]) == ("running", "INCOMPLETE", None)
    db.close()  # backend dies mid-run

    db = Database(path)
    assert db.recovered_runs == 1
    row = db.get_inspection(iid)
    assert row["status"] == "incomplete"
    assert row["surface_defect_count"] == 3  # counts so far are kept
    assert row["model_name"] == "m.pt"
    db.close()


def test_finish_stores_given_verdict_or_incomplete(db):
    a = db.start_inspection("A", "60x60")
    db.finish_inspection(a, {**ZERO, "edge_chipping_count": 1}, "REVIEW")
    b = db.start_inspection("B", "60x60")
    db.finish_inspection(b, {**ZERO, "edge_chipping_count": 1}, incomplete=True)
    c = db.start_inspection("C", "60x60")
    db.finish_inspection(c, {**ZERO, "edge_chipping_count": 1})  # default: line-run rule
    assert db.get_inspection(a)["final_verdict"] == "REVIEW"
    assert db.get_inspection(b)["verdict"] == "INCOMPLETE"
    assert db.get_inspection(b)["ended_at"] is not None
    assert db.get_inspection(c)["verdict"] == "REVIEW"


def test_resolve_review_keeps_ai_verdict(db):
    iid = db.record_spot_check("S", "60x60", ZERO, "REVIEW")
    row = db.resolve_review(iid, "FAIL", "visible chip", "Ana")
    assert row["ai_verdict"] == "REVIEW"
    assert row["final_verdict"] == row["verdict"] == "FAIL"
    assert row["resolved_by"] == "Ana" and row["resolved_at"]
    with pytest.raises(ValueError):
        db.resolve_review(iid, "PASS", "again", "Ana")  # already resolved
    with pytest.raises(LookupError):
        db.resolve_review(999, "PASS", "x", "Ana")
    passed = db.record_spot_check("S", "60x60", ZERO, "PASS")
    with pytest.raises(ValueError):
        db.resolve_review(passed, "FAIL", "x", "Ana")


def test_summary_separates_review_and_incomplete(db):
    for v in ("PASS", "PASS", "PASS", "FAIL", "REVIEW"):
        db.record_spot_check("S", "60x60", {**ZERO, "line_crack_count": 1}, v)
    db.finish_inspection(db.start_inspection("L", "60x60"), ZERO, incomplete=True)
    db.start_inspection("R", "60x60")
    s = db.summary()
    assert (s["pass_count"], s["fail_count"], s["review_count"]) == (3, 1, 1)
    assert (s["incomplete_count"], s["running_count"]) == (1, 1)
    assert s["pass_rate"] == 75.0  # PASS / (PASS + FAIL)
    assert s["total_inspections"] == 7
    assert s["top_defect"] == "line_crack"
    assert len(s["recent"]) == 5


def test_list_filters_and_pagination(db):
    for i in range(5):
        db.record_spot_check(f"B{i % 2}", "60x60", ZERO, "REVIEW" if i % 2 else "PASS")
    assert len(db.list_inspections(verdict="REVIEW")) == 2
    assert {r["batch_id"] for r in db.list_inspections(batch_id="B0")} == {"B0"}
    page = db.list_inspections(limit=2, offset=2)
    assert [r["id"] for r in page] == [3, 2]
    assert len(db.list_inspections(status="running")) == 0


def test_settings_round_trip(db):
    assert db.get_setting("thresholds") is None
    db.set_setting("thresholds", {"review": 0.5})
    db.set_setting("thresholds", {"review": 0.45})
    assert db.get_setting("thresholds") == {"review": 0.45}
    db.delete_setting("thresholds")
    assert db.get_setting("thresholds") is None


def test_upgrade_adds_handoff_snapshots_table(tmp_path):
    path = tmp_path / "v1.db"
    with sqlite3.connect(path) as conn:
        conn.executescript(V1_SCHEMA)
    db = Database(path)
    assert db.list_handoff_snapshots() == []
    assert db.save_handoff_snapshot("A", "2026-12-19", {"message": None}) is True
    assert db.save_handoff_snapshot("A", "2026-12-19", {"message": "again"}) is False
    db.close()
    db = Database(path)  # reopening keeps the saved snapshot
    assert db.get_handoff_snapshot("A", "2026-12-19")["summary"] == {"message": None}
    db.close()
