extends GutTest
## Loading stems made by tools/stems/split_stems.py, and using them in the recorder.

const ROOT := "user://test_stems"
const SONG := ROOT + "/Groove.wav"
const STEMS := ROOT + "/Groove.stems"


func before_each() -> void:
	_rm(ROOT)
	DirAccess.make_dir_recursive_absolute(STEMS)
	var wav := Metronome.build(ChartTiming.new(0.0, [[0.0, 120.0]]), 2.0)
	wav.save_to_wav(ProjectSettings.globalize_path(SONG))
	for n in ["drums", "bass", "vocals", "other"]:
		wav.save_to_wav(ProjectSettings.globalize_path(STEMS + "/%s.wav" % n))
	var analysis := {
		"version": 1, "rate": 100, "duration": 2.0,
		"tracks": {
			"mix": {"env": [10, 200, 30], "onsets": [0.0, 0.5]},
			"drums": {"env": [255, 0, 255], "onsets": [0.0, 0.5, 1.0]},
		},
		"tempo_estimate": {"bpm": 120.0, "offset": 0.02},
		"tempo_candidates": [{"bpm": 120.0, "offset": 0.02}, {"bpm": 180.0, "offset": 0.1}],
	}
	var f := FileAccess.open(STEMS + "/analysis.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(analysis))
	f.close()


func after_each() -> void:
	_rm(ROOT)


func _rm(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for s in DirAccess.get_directories_at(dir):
		_rm(dir.path_join(s))
	DirAccess.remove_absolute(dir)


func test_dir_for() -> void:
	assert_eq(StemSet.dir_for("/a/b/My Song.mp3"), "/a/b/My Song.stems")


func test_load_streams_and_analysis() -> void:
	var s := StemSet.new()
	assert_true(s.load_for(SONG))
	assert_eq(s.streams.keys(), ["drums", "bass", "vocals", "other"])
	assert_eq(s.envelope_names(), ["mix", "drums"])
	assert_eq(s.envelopes["drums"][0], 255)
	assert_eq(s.onsets["drums"].size(), 3)
	assert_almost_eq(s.tempo_bpm, 120.0, 0.001)
	assert_almost_eq(s.tempo_offset, 0.02, 0.0001)


func test_song_without_stems() -> void:
	var s := StemSet.new()
	assert_false(s.load_for(ROOT + "/Other Song.mp3"))


func test_recorder_picks_up_stems() -> void:
	var rec: ChartRecorder = load("res://scenes/recorder/recorder.tscn").instantiate()
	add_child_autofree(rec)
	assert_true(rec.load_audio(ProjectSettings.globalize_path(SONG)))
	assert_eq(rec.stem_players.size(), 4)
	assert_eq(rec.clock.players.size(), 6, "music, click and four stems play together")
	# Mix on, stems off by default; turning drums on makes them audible.
	assert_eq(rec.music.volume_db, 0.0)
	assert_eq(rec.stem_players["drums"].volume_db, -80.0)
	rec.set_track_on("drums", true)
	rec.set_track_on("mix", false)
	assert_eq(rec.stem_players["drums"].volume_db, 0.0)
	assert_eq(rec.music.volume_db, -80.0)
	assert_false(rec.track_buttons["mix"].button_pressed)
	# Drums waveform shown by default, under the ruler.
	assert_eq(rec.timeline.wave_name, "drums")
	assert_gt(rec.timeline.lanes_top(), ChartTimelineView.RULER)
	rec.set_wave_track("")
	assert_eq(rec.timeline.lanes_top(), ChartTimelineView.RULER)
	# Detected tempo can be applied.
	rec.use_detected_tempo()
	assert_almost_eq(rec.draft.bpm(), 120.0, 0.001)
	assert_almost_eq(rec.draft.offset, 0.02, 0.0001)


func test_clicking_the_wave_band_seeks() -> void:
	var view := ChartTimelineView.new()
	view.draft = ChartDraft.new()
	view.wave_env = PackedByteArray([100, 100])
	view.size = Vector2(800, 500)
	view.scroll_beat = 0.0
	add_child_autofree(view)
	watch_signals(view)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = Vector2(view.beat_to_x(2.0), ChartTimelineView.RULER + 10)
	view._gui_input(e)
	assert_signal_emitted(view, "seek_started")
	assert_eq(view.draft.notes.size(), 0)


func test_tempo_candidates_pickable() -> void:
	var rec: ChartRecorder = load("res://scenes/recorder/recorder.tscn").instantiate()
	add_child_autofree(rec)
	rec.load_audio(ProjectSettings.globalize_path(SONG))
	assert_eq(rec.stems.tempo_candidates.size(), 2)
	rec._on_tempo_menu(1)
	assert_almost_eq(rec.draft.bpm(), 180.0, 0.001)
	assert_almost_eq(rec.draft.offset, 0.1, 0.0001)
	rec._on_tempo_menu(101)
	assert_almost_eq(rec.draft.bpm(), 90.0, 0.001, "halve")


func test_slow_speed_compensates_effect_delay() -> void:
	var rec: ChartRecorder = load("res://scenes/recorder/recorder.tscn").instantiate()
	add_child_autofree(rec)
	assert_eq(rec.clock.effect_latency(), 0.0)
	rec.clock.set_speed(0.5)
	assert_almost_eq(rec.clock.effect_latency(), 2048.0 / AudioServer.get_mix_rate(), 0.0001)


func test_how_to_tab_exists() -> void:
	var rec: ChartRecorder = load("res://scenes/recorder/recorder.tscn").instantiate()
	add_child_autofree(rec)
	assert_eq(rec.tabs.get_tab_count(), 2)
	assert_eq(rec.tabs.get_tab_title(1), "How to")
