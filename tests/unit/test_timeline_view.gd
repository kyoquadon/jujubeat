extends GutTest
## Mouse behaviour of the recorder timeline, including multi-select.

var view: ChartTimelineView
var draft: ChartDraft


func before_each() -> void:
	draft = ChartDraft.new()
	view = ChartTimelineView.new()
	view.draft = draft
	view.size = Vector2(1064, ChartTimelineView.RULER + 16 * 20)
	view.scroll_beat = 0.0
	view.px_per_beat = 100.0
	view.snap_div = 4
	add_child_autofree(view)
	watch_signals(view)


func _pos(beat: float, lane: int) -> Vector2:
	return Vector2(view.beat_to_x(beat), view.lane_to_y(lane) + view.lane_height() * 0.5)


func _button(pos: Vector2, pressed: bool, shift := false, button := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = pos
	e.shift_pressed = shift
	view._gui_input(e)


func _move(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	view._gui_input(e)


func _click(pos: Vector2, shift := false) -> void:
	_button(pos, true, shift)
	_button(pos, false, shift)


func _drag(from: Vector2, to: Vector2, shift := false) -> void:
	_button(from, true, shift)
	_move(from.lerp(to, 0.5))
	_move(to)
	_button(to, false, shift)


func test_click_empty_adds_snapped_note_and_selects_it() -> void:
	_click(_pos(1.07, 5))
	assert_eq(draft.notes.size(), 1)
	assert_eq(draft.notes[0].panel, 5)
	assert_almost_eq(draft.notes[0].beat, 1.0, 0.0001)
	assert_eq(view.selected_ids(), [draft.notes[0].id])


func test_shift_click_builds_a_selection() -> void:
	var a := draft.add_note(0, 1.0)
	var b := draft.add_note(3, 2.0)
	_click(_pos(1.0, 0))
	_click(_pos(2.0, 3), true)
	var sel := view.selected_ids()
	sel.sort()
	assert_eq(sel, [a, b])
	_click(_pos(1.0, 0), true)
	assert_eq(view.selected_ids(), [b], "shift+click again removes it")


func test_plain_click_on_other_note_replaces_selection() -> void:
	draft.add_note(0, 1.0)
	var b := draft.add_note(3, 2.0)
	_click(_pos(1.0, 0))
	_click(_pos(2.0, 3))
	assert_eq(view.selected_ids(), [b])


func test_box_select() -> void:
	var a := draft.add_note(1, 1.0)
	var b := draft.add_note(2, 1.5)
	var c := draft.add_note(9, 1.5)
	_drag(_pos(0.6, 0), _pos(1.9, 4))
	var sel := view.selected_ids()
	sel.sort()
	assert_eq(sel, [a, b])
	assert_false(view.selected.has(c))
	assert_eq(draft.notes.size(), 3, "a box drag does not add a note")


func test_shift_box_adds_to_selection() -> void:
	var a := draft.add_note(1, 1.0)
	var c := draft.add_note(9, 3.0)
	view.select_only([c])
	_drag(_pos(0.6, 0), _pos(1.4, 2), true)
	var sel := view.selected_ids()
	sel.sort()
	assert_eq(sel, [a, c])


func test_dragging_moves_whole_selection_snapped() -> void:
	var a := draft.add_note(1, 1.0)
	var b := draft.add_note(4, 2.0)
	view.select_only([a, b])
	_drag(_pos(1.0, 1), _pos(1.55, 2))   # about +0.5 beat, +1 lane
	assert_almost_eq(draft.find(a).beat, 1.5, 0.0001)
	assert_eq(draft.find(a).panel, 2)
	assert_almost_eq(draft.find(b).beat, 2.5, 0.0001)
	assert_eq(draft.find(b).panel, 5)
	draft.undo()
	assert_almost_eq(draft.find(a).beat, 1.0, 0.0001, "the whole drag is one undo")


func test_drag_stops_at_blocking_note() -> void:
	var a := draft.add_note(1, 1.0)
	draft.add_note(1, 2.0)
	view.select_only([a])
	_drag(_pos(1.0, 1), _pos(2.0, 1))
	assert_true(draft.find(a).beat < 2.0, "did not land on the other note")


func test_right_click_deletes_whole_selection() -> void:
	var a := draft.add_note(1, 1.0)
	var b := draft.add_note(2, 1.0)
	var c := draft.add_note(3, 1.0)
	view.select_only([a, b])
	_button(_pos(1.0, 1), true, false, MOUSE_BUTTON_RIGHT)
	assert_null(draft.find(a))
	assert_null(draft.find(b))
	assert_not_null(draft.find(c))


func test_ruler_click_seeks() -> void:
	_click(Vector2(view.beat_to_x(3.0), 5))
	assert_signal_emitted_with_parameters(view, "seek_requested", [3.0])
	assert_eq(draft.notes.size(), 0)


func test_select_all_and_clear() -> void:
	draft.add_note(1, 1.0)
	draft.add_note(2, 1.0)
	view.select_all()
	assert_eq(view.selected_ids().size(), 2)
	view.clear_selection()
	assert_eq(view.selected_ids().size(), 0)


func test_drag_playhead_line_seeks_without_adding_notes() -> void:
	view.playhead_beat = 2.0
	var from := _pos(2.0, 7)
	from.x = view.beat_to_x(2.0) + 3.0   # just beside the line, still grabs it
	_drag(from, _pos(5.0, 7))
	assert_signal_emitted(view, "seek_started")
	assert_signal_emitted_with_parameters(view, "seek_requested", [5.0])
	assert_signal_emitted(view, "seek_finished")
	assert_eq(draft.notes.size(), 0)


func test_note_on_playhead_still_selects_the_note() -> void:
	var a := draft.add_note(7, 2.0)
	view.playhead_beat = 2.0
	_click(_pos(2.0, 7))
	assert_eq(view.selected_ids(), [a])
	assert_signal_not_emitted(view, "seek_started")


func test_breakdown_changes_where_clicks_snap() -> void:
	view.grid_div = 3                    # triplets
	_click(_pos(1.30, 2))
	assert_almost_eq(draft.notes[0].beat, 1.0 + 1.0 / 3.0, 0.0001)


func test_snap_off_places_notes_exactly() -> void:
	view.snap_enabled = false
	var x_beat := view.x_to_beat(view.beat_to_x(1.37))
	_click(_pos(1.37, 2))
	assert_almost_eq(draft.notes[0].beat, x_beat, 0.01)
	assert_eq(view.snap_div, 0)
	view.snap_enabled = true
	assert_eq(view.snap_div, view.grid_div)


func test_snap_div_setter_keeps_old_callers_working() -> void:
	view.snap_div = 0
	assert_false(view.snap_enabled)
	view.snap_div = 8
	assert_true(view.snap_enabled)
	assert_eq(view.grid_div, 8)


func test_scrolling_stays_on_the_song() -> void:
	view.song_seconds = 30.0              # 60 beats at 120 BPM
	view.scroll_beat = -500.0
	view.clamp_scroll()
	assert_gte(view.scroll_beat, -1.0 - 0.001, "cannot scroll far before the song")
	view.scroll_beat = 10000.0
	view.clamp_scroll()
	assert_lte(view.scroll_beat, 61.0, "cannot scroll far past the end")


func test_wheel_cannot_leave_the_song() -> void:
	view.song_seconds = 10.0
	for i in 200:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_WHEEL_UP
		e.pressed = true
		e.position = Vector2(400, 100)
		view._gui_input(e)
	assert_gte(view.scroll_beat, -1.0 - 0.001)
