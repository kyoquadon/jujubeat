extends GutTest
## Fixtures here are written by us for these tests (clean-room, see CLAUDE.md).

var loader: MemonLoader


func before_each() -> void:
	loader = MemonLoader.new()


func _doc(data: Dictionary, extra := {}) -> String:
	var d := {"version": "1.0.0", "data": data}
	d.merge(extra, true)
	return JSON.stringify(d)


func _expect_error(text: String, fragment: String) -> void:
	var song := loader.parse(text)
	assert_null(song, "should fail: " + fragment)
	assert_string_contains(loader.error, fragment)


func test_minimal_chart_uses_defaults() -> void:
	var song := loader.parse(_doc({"EXT": {"notes": [{"n": 0, "t": 240}, {"n": 15, "t": 480}]}}))
	assert_not_null(song, loader.error)
	var chart: Chart = song.charts["EXT"]
	assert_eq(chart.note_count(), 2)
	assert_eq(chart.notes[0].panel, 0)
	assert_almost_eq(chart.notes[0].beat, 1.0, 0.000001)
	assert_almost_eq(chart.notes[0].time, 0.5, 0.000001, "default 120 BPM, offset 0")
	assert_almost_eq(chart.notes[1].time, 1.0, 0.000001)
	assert_false(chart.notes[0].is_hold())


func test_metadata_and_audio_path_relative_to_file() -> void:
	var text := _doc({"BSC": {"level": 3, "notes": [{"n": 1, "t": 0}]}},
		{"metadata": {"title": "Test Song", "artist": "Us", "audio": "song.ogg"}})
	var song := loader.parse(text, "res://charts/test.memon")
	assert_eq(song.title, "Test Song")
	assert_eq(song.artist, "Us")
	assert_eq(song.audio_path, "res://charts/song.ogg")
	assert_eq(song.charts["BSC"].level, "3")


func test_mixed_number_time_and_resolution() -> void:
	var song := loader.parse(_doc({"ADV": {"resolution": 4, "notes": [
		{"n": 2, "t": 6}, {"n": 3, "t": [1, 2, 3]}]}}))
	assert_not_null(song, loader.error)
	var notes: Array = song.charts["ADV"].notes
	assert_almost_eq(notes[0].beat, 1.5, 0.000001)
	assert_almost_eq(notes[1].beat, 1.0 + 2.0 / 3.0, 0.000001)


func test_song_timing_with_bpm_change_and_offset() -> void:
	var timing := {"offset": 0.5, "resolution": 1, "bpms": [{"beat": 0, "bpm": 120}, {"beat": 4, "bpm": 150}]}
	var song := loader.parse(_doc({"EXT": {"notes": [{"n": 0, "t": 240 * 5}]}}, {"timing": timing}))
	assert_not_null(song, loader.error)
	assert_almost_eq(song.charts["EXT"].notes[0].time, 0.5 + 2.0 + 0.4, 0.000001)


func test_chart_timing_overrides_song_timing_per_key() -> void:
	var timing := {"offset": 1.0, "bpms": [{"beat": 0, "bpm": 60}]}
	var data := {
		"BSC": {"notes": [{"n": 0, "t": 240}]},
		"EXT": {"timing": {"bpms": [{"beat": 0, "bpm": 120}]}, "notes": [{"n": 0, "t": 240}]},
	}
	var song := loader.parse(_doc(data, {"timing": timing}))
	assert_almost_eq(song.charts["BSC"].notes[0].time, 2.0, 0.000001)
	assert_almost_eq(song.charts["EXT"].notes[0].time, 1.5, 0.000001, "offset still from song")


func test_numbers_written_as_strings() -> void:
	var timing := {"offset": "0.25", "bpms": [{"beat": 0, "bpm": "240"}]}
	var song := loader.parse(_doc({"EXT": {"level": "10.9", "notes": [{"n": 0, "t": 240}]}}, {"timing": timing}))
	assert_not_null(song, loader.error)
	assert_almost_eq(song.charts["EXT"].notes[0].time, 0.5, 0.000001)
	assert_eq(song.charts["EXT"].level, "10.9")


func test_hold_note() -> void:
	var song := loader.parse(_doc({"EXT": {"notes": [{"n": 9, "t": 0, "l": 480, "p": 1}]}}))
	assert_not_null(song, loader.error)
	var n: ChartNote = song.charts["EXT"].notes[0]
	assert_true(n.is_hold())
	assert_almost_eq(n.length, 2.0, 0.000001)
	assert_almost_eq(n.end_time, 1.0, 0.000001)
	assert_eq(n.tail_pos, 1)


func test_hold_tail_panels() -> void:
	# Panel 9 is row 2, column 1. Positions 0..2 are the other cells of its row
	# left to right, 3..5 the other cells of its column top to bottom.
	assert_eq(ChartNote.tail_panel_for(9, 0), 8)
	assert_eq(ChartNote.tail_panel_for(9, 1), 10)
	assert_eq(ChartNote.tail_panel_for(9, 2), 11)
	assert_eq(ChartNote.tail_panel_for(9, 3), 1)
	assert_eq(ChartNote.tail_panel_for(9, 4), 5)
	assert_eq(ChartNote.tail_panel_for(9, 5), 13)


func test_notes_sorted_by_time_and_indexed() -> void:
	var song := loader.parse(_doc({"EXT": {"notes": [
		{"n": 5, "t": 480}, {"n": 3, "t": 0}, {"n": 1, "t": 0}]}}))
	var notes: Array = song.charts["EXT"].notes
	assert_eq([notes[0].panel, notes[1].panel, notes[2].panel], [1, 3, 5])
	assert_eq([notes[0].index, notes[1].index, notes[2].index], [0, 1, 2])


func test_difficulty_order() -> void:
	var one := {"notes": [{"n": 0, "t": 0}]}
	var song := loader.parse(_doc({"EXT": one, "Edit": one, "BSC": one, "ADV": one}))
	assert_eq(song.difficulty_names(), ["BSC", "ADV", "EXT", "Edit"])


func test_errors() -> void:
	_expect_error("{not json", "not valid JSON")
	_expect_error(JSON.stringify({"data": {}}), "version")
	_expect_error(JSON.stringify({"version": "0.3.0", "data": {}}), "unsupported memon version")
	_expect_error(JSON.stringify({"version": "1.0.0"}), "data")
	_expect_error(_doc({}), "no charts")
	_expect_error(_doc({"EXT": {"notes": []}}), "no notes")
	_expect_error(_doc({"EXT": {"notes": [{"n": 16, "t": 0}]}}), "data.EXT.notes[0].n")
	_expect_error(_doc({"EXT": {"notes": [{"n": 1.5, "t": 0}]}}), "panel")
	_expect_error(_doc({"EXT": {"notes": [{"n": 1}]}}), "data.EXT.notes[0].t")
	_expect_error(_doc({"EXT": {"notes": [{"n": 1, "t": -1}]}}), "data.EXT.notes[0].t")
	_expect_error(_doc({"EXT": {"notes": [{"n": 1, "t": [0, 1, 0]}]}}), "data.EXT.notes[0].t")
	_expect_error(_doc({"EXT": {"notes": [{"n": 1, "t": 0, "l": 0, "p": 0}]}}), "data.EXT.notes[0].l")
	_expect_error(_doc({"EXT": {"notes": [{"n": 1, "t": 0, "l": 240}]}}), "data.EXT.notes[0].p")
	_expect_error(_doc({"EXT": {"notes": [{"n": 1, "t": 0, "l": 240, "p": 6}]}}), "data.EXT.notes[0].p")
	_expect_error(_doc({"EXT": {"resolution": 0, "notes": [{"n": 1, "t": 0}]}}), "data.EXT.resolution")


func test_timing_errors() -> void:
	var one := {"EXT": {"notes": [{"n": 0, "t": 0}]}}
	_expect_error(_doc(one, {"timing": {"bpms": []}}), "timing.bpms")
	_expect_error(_doc(one, {"timing": {"bpms": [{"beat": 0, "bpm": 0}]}}), "timing.bpms[0].bpm")
	_expect_error(_doc(one, {"timing": {"bpms": [{"beat": 0, "bpm": 120}, {"beat": 0, "bpm": 140}]}}), "same beat")
	_expect_error(_doc(one, {"timing": {"offset": "soon"}}), "timing.offset")


func test_overlapping_notes_rejected() -> void:
	_expect_error(_doc({"EXT": {"notes": [{"n": 4, "t": 0}, {"n": 4, "t": 0}]}}), "overlap")
	_expect_error(_doc({"EXT": {"notes": [{"n": 4, "t": 0, "l": 480, "p": 0}, {"n": 4, "t": 240}]}}), "overlap")


func test_load_path_missing_file() -> void:
	assert_null(loader.load_path("res://charts/does_not_exist.memon"))
	assert_string_contains(loader.error, "could not open")
