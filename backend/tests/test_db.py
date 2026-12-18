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
