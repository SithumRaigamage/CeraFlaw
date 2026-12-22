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


def test_object_keeps_id_through_a_missed_frame():
    t = Tracker(max_missed=2)
    t.update([(100, 100, 120, 120)])
    t.update([])  # detector missed it for one frame
    assert t.update([(105, 100, 125, 120)])[0][4] == 0


def test_object_is_forgotten_after_max_missed_frames():
    t = Tracker(max_missed=1)
    t.update([(100, 100, 120, 120)])
    t.update([])
    t.update([])
    assert t.update([(100, 100, 120, 120)])[0][4] == 1


def test_nearest_object_wins_and_ids_are_not_shared():
    t = Tracker()
    t.update([(100, 100, 120, 120), (125, 100, 145, 120)])  # ids 0 and 1, 25 px apart
    out = t.update([(124, 100, 144, 120), (101, 100, 121, 120)])
    assert [o[4] for o in out] == [1, 0]
