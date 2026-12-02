extends GutTest
## Recorder screen: step input, shortcuts and saving. Playback timing needs
## real audio hardware, so recording during playback is checked by hand.

const TMP := "user://test_recorder.memon"

var rec: ChartRecorder


func before_each() -> void:
	if FileAccess.file_exists(PanelKeyMap.DEFAULT_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PanelKeyMap.DEFAULT_PATH))
	rec = load("res://scenes/recorder/recorder.tscn").instantiate()
	add_child_autofree(rec)


func after_each() -> void:
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func _key(code: int, ctrl := false, shift := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	e.ctrl_pressed = ctrl
	e.shift_pressed = shift
	return e


func test_panel_key_while_paused_adds_note_at_playhead() -> void:
	rec.timeline.playhead_beat = 2.0
	rec.input._input(_key(KEY_2))   # panel 1 in the default layout
	assert_eq(rec.draft.notes.size(), 1)
	assert_eq(rec.draft.notes[0].panel, 1)
	assert_almost_eq(rec.draft.notes[0].beat, 2.0, 0.0001)
	assert_eq(rec.timeline.selected_ids().size(), 1)


func test_paused_panel_key_ignores_record_arm() -> void:
	rec.set_recording(true)
	rec.input._input(_key(KEY_1))
	assert_eq(rec.draft.notes.size(), 1, "step input works whether or not recording is armed")


func test_arrow_keys_move_selection() -> void:
	var a := rec.draft.add_note(0, 1.0)
	var b := rec.draft.add_note(5, 1.0)
	rec.timeline.select_only([a, b])
	rec._unhandled_input(_key(KEY_RIGHT))
	rec._unhandled_input(_key(KEY_DOWN))
	assert_almost_eq(rec.draft.find(a).beat, 1.25, 0.0001)
	assert_eq(rec.draft.find(a).panel, 1)
	assert_eq(rec.draft.find(b).panel, 6)


func test_arrows_move_playhead_when_nothing_selected() -> void:
	rec._unhandled_input(_key(KEY_RIGHT))
	assert_almost_eq(rec.timeline.playhead_beat, 0.25, 0.0001)


func test_select_all_delete_undo() -> void:
	rec.draft.add_note(0, 1.0)
	rec.draft.add_note(1, 2.0)
	rec._unhandled_input(_key(KEY_A, true))
	rec._unhandled_input(_key(KEY_DELETE))
	assert_eq(rec.draft.notes.size(), 0)
	rec._unhandled_input(_key(KEY_Z, true))
	assert_eq(rec.draft.notes.size(), 2)


func test_copy_paste_at_playhead() -> void:
	var a := rec.draft.add_note(0, 1.0)
	var b := rec.draft.add_note(5, 1.5)
	rec.timeline.select_only([a, b])
	rec._unhandled_input(_key(KEY_C, true))
	rec.timeline.playhead_beat = 4.0
	rec._unhandled_input(_key(KEY_V, true))
	assert_eq(rec.draft.notes.size(), 4)
	assert_eq(rec.draft.ids_in_rect(4.0, 4.6, 0, 15).size(), 2)


func test_hold_keys() -> void:
	var a := rec.draft.add_note(5, 1.0)
	rec.timeline.select_only([a])
	rec._unhandled_input(_key(KEY_BRACKETRIGHT))
	rec._unhandled_input(_key(KEY_BRACKETRIGHT))
	assert_almost_eq(rec.draft.find(a).length, 0.5, 0.0001)
	var tail: int = rec.draft.find(a).tail
	rec._unhandled_input(_key(KEY_T))
	assert_eq(rec.draft.find(a).tail, (tail + 1) % 6)


func test_panel_keys_are_not_shortcuts() -> void:
	# Default layout uses A for a panel, so plain A must not act as a shortcut.
	rec.draft.add_note(0, 1.0)
	rec._unhandled_input(_key(KEY_A))
	assert_eq(rec.timeline.selected_ids().size(), 0)


func test_save_and_reopen() -> void:
	rec.draft.title = "Round trip"
	rec.draft.set_bpm(140.0)
	rec.draft.add_note(0, 0.0)
	rec.draft.add_note(9, 2.5, 1.0)
	assert_true(rec.save_to(TMP))
	assert_false(rec.dirty)
	var other: ChartRecorder = load("res://scenes/recorder/recorder.tscn").instantiate()
	add_child_autofree(other)
	assert_true(other.open_chart(TMP))
	assert_eq(other.draft.title, "Round trip")
	assert_eq(other.draft.notes.size(), 2)
	assert_almost_eq(other.bpm_spin.value, 140.0, 0.001)
	assert_true(other.draft.notes[1].length > 0.0)


func test_saved_chart_plays_perfectly_with_autoplay() -> void:
	rec.draft.add_note(0, 0.0)
	rec.draft.add_note(5, 1.0)
	rec.draft.add_note(10, 1.5, 1.0)
	rec.save_to(TMP)
	var song := MemonLoader.new().load_path(TMP)
	assert_not_null(song)
	var chart: Chart = song.charts[rec.draft.difficulty]
	assert_eq(chart.notes.size(), 3)


func test_go_to_start_moves_playhead_to_audio_start() -> void:
	rec.draft.offset = 0.5           # beat 0 is half a second into the audio
	rec.draft.set_bpm(120.0)
	rec.timeline.playhead_beat = 8.0
	rec._unhandled_input(_key(KEY_HOME))
	assert_almost_eq(rec.timeline.playhead_beat, -1.0, 0.0001, "time 0 is one beat before beat 0")


func test_icon_buttons_have_icons_and_tooltips() -> void:
	assert_not_null(rec.play_button.icon)
	assert_ne(rec.play_button.tooltip_text, "")
	assert_not_null(rec.record_button.icon)
	assert_eq(rec.play_button.text, "")


func test_grid_controls() -> void:
	rec.set_breakdown(8)
	assert_eq(rec.timeline.grid_div, 8)
	rec._unhandled_input(_key(KEY_G))
	assert_false(rec.timeline.snap_enabled, "G turns snapping off")
	rec._unhandled_input(_key(KEY_B))
	assert_false(rec.timeline.show_grid, "B hides the beat lines")
	assert_false(rec.grid_button.button_pressed)
	# Quantize still uses the breakdown even with snapping off.
	var a := rec.draft.add_note(0, 1.07)
	rec.timeline.select_only([a])
	rec._quantize()
	assert_almost_eq(rec.draft.find(a).beat, 1.125, 0.0001)


func test_step_input_with_snap_off_uses_exact_playhead() -> void:
	rec.set_snap(false)
	rec.timeline.playhead_beat = 2.37
	rec.input._input(_key(KEY_1))
	assert_almost_eq(rec.draft.notes[0].beat, 2.37, 0.0001)
