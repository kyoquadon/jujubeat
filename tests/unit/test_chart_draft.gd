extends GutTest

var d: ChartDraft


func before_each() -> void:
	d = ChartDraft.new()


func _beats() -> Array:
	return d.notes.map(func(n): return [n.panel, n.beat])


# ---- adding, snapping, removing ------------------------------------------

func test_snap() -> void:
	assert_almost_eq(ChartDraft.snap_beat(1.13, 4), 1.25, 0.0001)
	assert_almost_eq(ChartDraft.snap_beat(1.13, 3), 1.0, 0.0001)
	assert_almost_eq(ChartDraft.snap_beat(1.13, 0), 1.13, 0.0001, "0 means snapping off")


func test_add_keeps_notes_sorted() -> void:
	d.add_note(5, 2.0)
	d.add_note(1, 1.0)
	d.add_note(0, 2.0)
	assert_eq(_beats(), [[1, 1.0], [0, 2.0], [5, 2.0]])


func test_add_on_same_panel_and_beat_replaces() -> void:
	d.add_note(3, 1.0)
	d.add_note(3, 1.0)
	assert_eq(d.notes.size(), 1)


func test_add_inside_hold_replaces_hold() -> void:
	var h := d.add_note(3, 1.0, 2.0)
	d.add_note(3, 2.0)
	assert_null(d.find(h), "tap landed inside the hold on the same panel")
	assert_eq(d.notes.size(), 1)


func test_negative_beat_rejected() -> void:
	assert_eq(d.add_note(0, -1.0), -1)
	assert_eq(d.add_note(16, 1.0), -1)
	assert_eq(d.notes.size(), 0)


func test_remove() -> void:
	var a := d.add_note(0, 1.0)
	var b := d.add_note(1, 1.0)
	d.remove_ids([a])
	assert_null(d.find(a))
	assert_not_null(d.find(b))


# ---- moving a selection --------------------------------------------------

func test_move_several_notes_together() -> void:
	var a := d.add_note(0, 1.0)
	var b := d.add_note(5, 1.5)
	var c := d.add_note(9, 3.0)
	assert_true(d.move_ids([a, b], 0.5, 1))
	assert_eq(d.find(a).panel, 1)
	assert_almost_eq(d.find(a).beat, 1.5, 0.0001)
	assert_eq(d.find(b).panel, 6)
	assert_almost_eq(d.find(b).beat, 2.0, 0.0001)
	assert_almost_eq(d.find(c).beat, 3.0, 0.0001, "unselected note stays")


func test_move_rejected_off_the_grid() -> void:
	var a := d.add_note(15, 1.0)
	var b := d.add_note(0, 1.0)
	assert_false(d.move_ids([a, b], 0.0, 1), "panel 15 cannot move to 16")
	assert_false(d.move_ids([a, b], -2.0, 0), "cannot move before beat 0")
	assert_eq(d.find(a).panel, 15)


func test_move_rejected_onto_unselected_note() -> void:
	var a := d.add_note(0, 1.0)
	d.add_note(0, 2.0)
	assert_false(d.move_ids([a], 1.0, 0))
	assert_almost_eq(d.find(a).beat, 1.0, 0.0001)


func test_selected_notes_can_pass_each_other() -> void:
	var a := d.add_note(0, 1.0)
	var b := d.add_note(0, 2.0)
	assert_true(d.move_ids([a, b], 1.0, 0), "a lands where b was, but b moves too")


func test_ids_in_rect() -> void:
	var a := d.add_note(0, 1.0)
	var b := d.add_note(6, 2.0)
	d.add_note(6, 5.0)
	d.add_note(12, 2.0)
	var ids := d.ids_in_rect(0.5, 3.0, 0, 7)
	ids.sort()
	assert_eq(ids, [a, b])


# ---- holds ---------------------------------------------------------------

func test_hold_length_and_tail() -> void:
	var a := d.add_note(5, 1.0)
	d.set_length([a], 1.5)
	assert_almost_eq(d.find(a).length, 1.5, 0.0001)
	assert_between(d.find(a).tail, 0, 5)
	var before: int = d.find(a).tail
	d.cycle_tail([a])
	assert_eq(d.find(a).tail, (before + 1) % 6)
	d.set_length([a], 0.0)
	assert_eq(d.find(a).tail, -1, "a tap has no tail")


func test_hold_cannot_grow_into_next_note() -> void:
	var a := d.add_note(5, 1.0)
	d.add_note(5, 2.0)
	assert_false(d.set_length([a], 1.5))
	assert_almost_eq(d.find(a).length, 0.0, 0.0001)


func test_default_tail_points_at_a_neighbour() -> void:
	for p in PanelGrid.COUNT:
		var t := ChartDraft.default_tail(p)
		var tail_panel := ChartNote.tail_panel_for(p, t)
		var dist: int = abs(PanelGrid.row_of(tail_panel) - PanelGrid.row_of(p)) \
			+ abs(PanelGrid.col_of(tail_panel) - PanelGrid.col_of(p))
		assert_eq(dist, 1, "panel %d" % p)


# ---- quantize, undo ------------------------------------------------------

func test_quantize_selected_only() -> void:
	var a := d.add_note(0, 1.07)
	var b := d.add_note(1, 2.93)
	d.quantize([a], 4)
	assert_almost_eq(d.find(a).beat, 1.0, 0.0001)
	assert_almost_eq(d.find(b).beat, 2.93, 0.0001)
	d.quantize([], 4)
	assert_almost_eq(d.find(b).beat, 3.0, 0.0001, "empty list means all notes")


func test_undo_and_redo() -> void:
	d.add_note(0, 1.0)
	d.add_note(1, 2.0)
	assert_true(d.undo())
	assert_eq(d.notes.size(), 1)
	assert_true(d.redo())
	assert_eq(d.notes.size(), 2)


func test_gesture_is_one_undo_step() -> void:
	var a := d.add_note(0, 1.0)
	d.begin_gesture()
	d.move_ids([a], 0.25, 0)
	d.move_ids([a], 0.25, 0)
	d.move_ids([a], 0.25, 0)
	d.end_gesture()
	d.undo()
	assert_almost_eq(d.find(a).beat, 1.0, 0.0001)


func test_new_edit_clears_redo() -> void:
	d.add_note(0, 1.0)
	d.undo()
	d.add_note(2, 1.0)
	assert_false(d.redo())


# ---- memon round trip ----------------------------------------------------

func test_memon_round_trip() -> void:
	d.title = "Test Song"
	d.artist = "Us"
	d.audio_file = "song.ogg"
	d.difficulty = "ADV"
	d.level = 6
	d.offset = 0.25
	d.set_bpm(150.0)
	d.add_note(0, 0.0)
	d.add_note(15, 1.5)
	var h := d.add_note(6, 2.0, 1.0)
	var text := d.to_memon_text()
	var loader := MemonLoader.new()
	var song := loader.parse(text, "/tmp/x/test.memon")
	assert_not_null(song, loader.error)
	assert_eq(song.title, "Test Song")
	assert_eq(song.audio_path, "/tmp/x/song.ogg")
	var chart: Chart = song.charts["ADV"]
	assert_eq(chart.notes.size(), 3)
	assert_almost_eq(chart.timing.bpm_at(0.0), 150.0, 0.001)
	assert_almost_eq(chart.notes[0].time, 0.25, 0.0001)
	assert_almost_eq(chart.notes[1].beat, 1.5, 0.0001)
	assert_true(chart.notes[2].is_hold())
	assert_eq(chart.notes[2].tail_pos, d.find(h).tail)


func test_import_from_song_keeps_other_difficulties() -> void:
	d.difficulty = "EXT"
	d.add_note(3, 1.0)
	var other := ChartDraft.new()
	other.difficulty = "BSC"
	other.add_note(0, 2.0)
	# Build a two-difficulty file by hand from the two drafts.
	var a: Dictionary = JSON.parse_string(d.to_memon_text())
	var b: Dictionary = JSON.parse_string(other.to_memon_text())
	a.data["BSC"] = b.data["BSC"]
	var text := JSON.stringify(a)

	var loaded := ChartDraft.from_memon_text(text, "EXT")
	assert_not_null(loaded)
	assert_eq(loaded.notes.size(), 1)
	assert_eq(loaded.notes[0].panel, 3)
	assert_true(loaded.other_charts.has("BSC"))
	var song := MemonLoader.new().parse(loaded.to_memon_text())
	assert_true(song.charts.has("BSC"), "untouched difficulty written back")
	assert_true(song.charts.has("EXT"))


func test_import_picks_first_difficulty_when_missing() -> void:
	d.difficulty = "ADV"
	d.add_note(1, 1.0)
	var loaded := ChartDraft.from_memon_text(d.to_memon_text(), "EXT")
	assert_eq(loaded.difficulty, "ADV")


func test_import_bad_text_returns_null() -> void:
	assert_null(ChartDraft.from_memon_text("{not json", "EXT"))
