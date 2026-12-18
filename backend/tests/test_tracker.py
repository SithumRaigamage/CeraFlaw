from ceraflaw.tracker import Tracker


def test_new_objects_get_unique_ids():
    t = Tracker()
    out = t.update([(0, 0, 10, 10), (200, 200, 210, 210)])
    assert [o[4] for o in out] == [0, 1]


def test_object_keeps_id_when_it_moves_a_little():
    t = Tracker()
    t.update([(100, 100, 120, 120)])
    out = t.update([(110, 100, 130, 120)])  # centre moved 10px
    assert out[0][4] == 0


def test_object_gets_new_id_after_large_jump():
    t = Tracker()
    t.update([(100, 100, 120, 120)])
    out = t.update([(400, 100, 420, 120)])
    assert out[0][4] == 1


def test_boxes_are_returned_unchanged_as_xyxy():
    t = Tracker()
    assert t.update([(1, 2, 3, 4)]) == [(1, 2, 3, 4, 0)]


def test_reset_clears_ids():
    t = Tracker()
    t.update([(0, 0, 10, 10)])
    t.reset()
    assert t.update([(500, 500, 510, 510)])[0][4] == 0
