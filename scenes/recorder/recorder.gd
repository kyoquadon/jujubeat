class_name ChartRecorder
extends Control
## Chart recorder: play a song at full or slower speed, press the panel keys
## (or touch the board) to record notes, then pause and fix them on the
## timeline. Saves memon 1.0.0 files the game can play.
##
## Keys (panel keys always win if you remapped one of these):
##   Space play/pause   Ctrl+R record on/off   Home back to start
##   Left/Right  move selection by one snap step (or the playhead if nothing is selected)
##   Up/Down     move selection one lane     Delete  delete selection
##   [ / ]       shorten / lengthen hold     T  change hold tail cell
##   Ctrl+A select all   Esc clear selection   Ctrl+C / Ctrl+V copy, paste at playhead
##   Ctrl+Z undo   Ctrl+Y redo   Ctrl+Q quantize   Ctrl+S save
##   G snap on/off   B show/hide beat lines

const START_MENU := "res://scenes/start_menu.tscn"
## Beat breakdowns: grid lines per beat. 3, 6, 12 and 24 are for triplets.
const BREAKDOWNS: Array[int] = [1, 2, 3, 4, 6, 8, 12, 16, 24, 32]
const SPEEDS: Array[float] = [1.0, 0.75, 0.5]
const DIFFS: Array[String] = ["BSC", "ADV", "HARD", "EXT"]
const MIN_HOLD_BEATS := 0.5   # shorter key presses record as taps
const DEFAULT_LENGTH := 120.0 # seconds of click track when no song is loaded

## Set by the start menu to open the recorder with a song already loaded.
static var pending_audio := ""

var draft := ChartDraft.new()
var clock: RecorderClock
var recording := false
var save_path := ""
var audio_path := ""
var dirty := false

var music: AudioStreamPlayer
var click: AudioStreamPlayer
var input: PanelInput
var board: RecorderBoard
var timeline: ChartTimelineView
var body: BoxContainer
var status: Label

var play_button: Button
var record_button: Button
var click_button: Button
var speed_option: OptionButton
var snap_option: OptionButton    ## beat breakdown
var snap_button: Button
var grid_button: Button
var diff_option: OptionButton
var title_edit: LineEdit
var artist_edit: LineEdit
var level_spin: SpinBox
var bpm_spin: SpinBox
var offset_spin: SpinBox
var latency_spin: SpinBox
var holds_check: CheckBox

var stems := StemSet.new()
var stem_players := {}         ## stem name -> AudioStreamPlayer
var tracks_row: HFlowContainer
var track_buttons := {}        ## "mix" or stem name -> toggle Button
var wave_option: OptionButton
var tempo_button: MenuButton
var tabs: TabContainer
var stems_hint: Label

var open_audio_dialog: FileDialog
var open_chart_dialog: FileDialog
var save_dialog: FileDialog

var _pressed := {}             # panel -> {id, beat} while a key is held during recording
var _clipboard: Array = []     # [{panel, beat (relative), length, tail}]
var _taps: Array[float] = []
var _click_dirty := true
var _click_timer := 0.0
var _leave_armed := false
var _message := ""
var _scrub_resume := false
var _shown_playing := false
var _icons := {}


func _ready() -> void:
	_build_ui()
	clock = RecorderClock.new([music, click] as Array[AudioStreamPlayer])
	clock.setup_bus()
	timeline.draft = draft
	board.draft = draft
	_refresh_key_labels()
	_sync_fields_from_draft()
	_rebuild_click()
	_set_message("Open a song (mp3, ogg or wav), or record against the click. Space plays, Ctrl+R arms recording.")
	var songs := ProjectSettings.globalize_path(SongLibrary.songs_dir())
	open_audio_dialog.current_dir = songs
	open_chart_dialog.current_dir = songs
	if pending_audio != "":
		var a := pending_audio
		pending_audio = ""
		load_audio(a)


# ---- Frame update ----------------------------------------------------------

func _process(delta: float) -> void:
	# Typing in a text box must not record notes.
	var focus := get_viewport().gui_get_focus_owner()
	input.listening = not (focus is LineEdit)

	if _click_dirty:
		_click_timer -= delta
		if _click_timer <= 0.0:
			_rebuild_click()

	var timing := draft.timing()
	if clock.playing:
		var t := clock.now()
		timeline.playhead_beat = timing.seconds_to_beat(t)
		timeline.follow(timeline.playhead_beat)
		board.time = t
	else:
		board.time = timing.beat_to_seconds(timeline.playhead_beat)
	if clock.playing != _shown_playing:
		_shown_playing = clock.playing
		play_button.icon = _icon("pause" if clock.playing else "play")
		play_button.tooltip_text = "Pause (Space)" if clock.playing else "Play from the playhead (Space)"
	timeline.queue_redraw()
	board.queue_redraw()
	_refresh_status()


# ---- Recording -------------------------------------------------------------

func _on_panel_pressed(panel: int, _usec: int) -> void:
	board.held[panel] = 1
	var beat: float
	if clock.playing:
		if not recording:
			return
		var t := clock.now() - latency_spin.value / 1000.0
		beat = draft.timing().seconds_to_beat(t)
		if timeline.snap_div > 0:
			beat = timeline.snap_to_grid(beat)
	else:
		# Step input while paused: put a note at the playhead.
		beat = timeline.snap_to_grid(timeline.playhead_beat)
	if beat < 0.0:
		return
	var id := draft.add_note(panel, beat)
	if id == -1:
		return
	board.flash(panel)
	_mark_dirty()
	if clock.playing:
		_pressed[panel] = {"id": id, "beat": beat}
	else:
		timeline.select_only([id])


func _on_panel_released(panel: int, _usec: int) -> void:
	board.held[panel] = 0
	if not _pressed.has(panel):
		return
	var info: Dictionary = _pressed[panel]
	_pressed.erase(panel)
	if not holds_check.button_pressed or not clock.playing:
		return
	var t := clock.now() - latency_spin.value / 1000.0
	var length := draft.timing().seconds_to_beat(t) - float(info.beat)
	if length < MIN_HOLD_BEATS:
		return
	if timeline.snap_div > 0:
		length = maxf(timeline.snap_to_grid(length), 1.0 / timeline.snap_div)
	draft.set_length([info.id], length)


func set_recording(on: bool) -> void:
	recording = on
	record_button.set_pressed_no_signal(on)
	record_button.text = "REC" if on else ""
	record_button.modulate = Color(1, 0.35, 0.35) if on else Color.WHITE


func set_breakdown(divisions: int) -> void:
	timeline.grid_div = maxi(divisions, 1)
	snap_option.select(BREAKDOWNS.find(timeline.grid_div))
	timeline.queue_redraw()


func set_snap(on: bool) -> void:
	timeline.snap_enabled = on
	snap_button.set_pressed_no_signal(on)
	snap_button.modulate = Color.WHITE if on else Color(1, 1, 1, 0.45)
	_set_message("Snapping %s." % ("on: notes land on the grid" if on else "off: notes go exactly where you put them"))


func set_show_grid(on: bool) -> void:
	timeline.show_grid = on
	grid_button.set_pressed_no_signal(on)
	grid_button.modulate = Color.WHITE if on else Color(1, 1, 1, 0.45)
	timeline.queue_redraw()


## Jumps to the very start of the song and plays.
func play_from_start() -> void:
	go_to_start()
	if not clock.playing:
		toggle_play()


## Moves the playhead to the start of the audio (which may be before beat 0).
func go_to_start() -> void:
	_seek_beat(minf(draft.timing().seconds_to_beat(0.0), 0.0))


## Dragging the playhead while playing pauses, then plays on from where it was let go.
func _on_seek_started() -> void:
	_scrub_resume = clock.playing
	if clock.playing:
		clock.pause()
		_pressed.clear()


func _on_seek_finished() -> void:
	if _scrub_resume:
		_scrub_resume = false
		toggle_play()


func toggle_play() -> void:
	if not clock.playing:
		clock.seek(maxf(draft.timing().beat_to_seconds(timeline.playhead_beat), 0.0))
	clock.toggle()
	_pressed.clear()


# ---- Keyboard shortcuts ----------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed:
		return
	var k: InputEventKey = event
	var code := k.keycode
	if not k.ctrl_pressed and (input.key_map.panel_for(k.physical_keycode) != -1
			or input.key_map.panel_for(code) != -1):
		return   # it is a panel key
	var step := 1.0 / timeline.grid_div
	var sel := timeline.selected_ids()
	var handled := true
	if k.ctrl_pressed:
		match code:
			KEY_R: set_recording(not recording)
			KEY_A: timeline.select_all()
			KEY_Z:
				if k.shift_pressed:
					_redo()
				else:
					_undo()
			KEY_Y: _redo()
			KEY_S: save()
			KEY_Q: _quantize()
			KEY_C: _copy()
			KEY_V: _paste()
			_: handled = false
	else:
		match code:
			KEY_SPACE: toggle_play()
			KEY_HOME: go_to_start()
			KEY_ESCAPE: timeline.clear_selection()
			KEY_DELETE, KEY_BACKSPACE:
				draft.remove_ids(sel)
				timeline.clear_selection()
				_mark_dirty()
			KEY_LEFT, KEY_RIGHT:
				var d := step if code == KEY_RIGHT else -step
				if sel.is_empty():
					_seek_beat(maxf(timeline.snap_to_grid(timeline.playhead_beat) + d, 0.0))
				elif draft.move_ids(sel, d, 0):
					_mark_dirty()
			KEY_UP, KEY_DOWN:
				if draft.move_ids(sel, 0.0, -1 if code == KEY_UP else 1):
					_mark_dirty()
			KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
				if draft.change_length(sel, step if code == KEY_BRACKETRIGHT else -step):
					_mark_dirty()
			KEY_T:
				draft.cycle_tail(sel)
				_mark_dirty()
			KEY_G: set_snap(not timeline.snap_enabled)
			KEY_B: set_show_grid(not timeline.show_grid)
			_: handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _undo() -> void:
	if draft.undo():
		_mark_dirty()


func _redo() -> void:
	if draft.redo():
		_mark_dirty()


func _quantize() -> void:
	var sel := timeline.selected_ids()
	draft.quantize(sel, timeline.grid_div)
	_mark_dirty()
	_set_message("Snapped %s to the 1/%d beat grid." % ["the selection" if not sel.is_empty() else "all notes", timeline.grid_div])


func _copy() -> void:
	var sel := timeline.selected_ids()
	if sel.is_empty():
		return
	var notes := sel.map(func(id): return draft.find(id))
	var first := INF
	for n in notes:
		first = minf(first, n.beat)
	_clipboard = notes.map(func(n): return {"panel": n.panel, "beat": n.beat - first,
		"length": n.length, "tail": n.tail})
	_set_message("Copied %d notes. Move the playhead and press Ctrl+V to paste." % _clipboard.size())


func _paste() -> void:
	if _clipboard.is_empty():
		return
	var at := timeline.snap_to_grid(timeline.playhead_beat)
	var ids := []
	draft.begin_gesture()
	for c in _clipboard:
		var id := draft.add_note(c.panel, at + c.beat, c.length, c.tail)
		if id != -1:
			ids.append(id)
	draft.end_gesture()
	timeline.select_only(ids)
	_mark_dirty()


func _seek_beat(beat: float) -> void:
	timeline.playhead_beat = beat
	clock.seek(maxf(draft.timing().beat_to_seconds(beat), 0.0))
	timeline.follow(beat)


# ---- Files -----------------------------------------------------------------

func load_audio(path: String) -> bool:
	var stream: AudioStream = null
	match path.get_extension().to_lower():
		"mp3": stream = AudioStreamMP3.load_from_file(path)
		"ogg": stream = AudioStreamOggVorbis.load_from_file(path)
		"wav": stream = AudioStreamWAV.load_from_file(path)
	if stream == null:
		_set_message("Could not open %s. Use mp3, ogg or wav." % path.get_file())
		return false
	clock.pause()
	music.stream = stream
	timeline.song_seconds = stream.get_length()
	audio_path = path
	draft.audio_file = path.get_file()
	if draft.title == "":
		draft.title = path.get_file().get_basename()
		title_edit.text = draft.title
	_queue_click()
	_set_message("Loaded %s (%.0f s)." % [path.get_file(), stream.get_length()])
	load_stems(path)
	go_to_start()
	return true


# ---- Stems -----------------------------------------------------------------

## Loads the stems made by the stem splitter for this song, if any.
func load_stems(song_path: String) -> bool:
	for p in stem_players.values():
		p.queue_free()
	stem_players.clear()
	var found := stems.load_for(song_path)
	var players: Array[AudioStreamPlayer] = [music, click]
	for name in StemSet.ORDER:
		if stems.streams.has(name):
			var pl := AudioStreamPlayer.new()
			pl.stream = stems.streams[name]
			add_child(pl)
			stem_players[name] = pl
			players.append(pl)
	clock.players = players
	clock.setup_bus()
	_build_track_buttons()
	if found:
		var note := ""
		if not stems.tempo_candidates.is_empty():
			note = " Pick a tempo from Detected tempo to line the grid up."
		_set_message(_message + " Stems loaded." + note)
	return found


## Turns a track on or off. All tracks keep playing in sync; off is silent.
func set_track_on(name: String, on: bool) -> void:
	var player: AudioStreamPlayer = music if name == "mix" else stem_players.get(name)
	if player == null:
		return
	player.volume_db = 0.0 if on else -80.0
	if track_buttons.has(name):
		track_buttons[name].set_pressed_no_signal(on)
		track_buttons[name].modulate = Color.WHITE if on else Color(1, 1, 1, 0.45)


func set_wave_track(name: String) -> void:
	if name == "" or not stems.envelopes.has(name):
		timeline.wave_env = PackedByteArray()
		timeline.wave_onsets = PackedFloat32Array()
		timeline.wave_name = ""
	else:
		timeline.wave_env = stems.envelopes[name]
		timeline.wave_onsets = stems.onsets.get(name, PackedFloat32Array())
		timeline.wave_rate = stems.rate
		timeline.wave_name = name
	timeline.queue_redraw()


## Applies tempo candidate `index` (0 = best match).
func use_detected_tempo(index: int = 0) -> void:
	if index < 0 or index >= stems.tempo_candidates.size():
		return
	var c: Dictionary = stems.tempo_candidates[index]
	bpm_spin.value = c.bpm
	offset_spin.value = c.offset
	_set_message("Using %.1f BPM, offset %.3f s. Play with the click on: if the clicks drift from the drums, try another tempo from the list." % [c.bpm, c.offset])


func _on_tempo_menu(id: int) -> void:
	match id:
		100:
			bpm_spin.value = draft.bpm() * 2.0
			_set_message("Doubled to %.1f BPM." % draft.bpm())
		101:
			bpm_spin.value = draft.bpm() / 2.0
			_set_message("Halved to %.1f BPM." % draft.bpm())
		_:
			use_detected_tempo(id)


func _build_track_buttons() -> void:
	for c in tracks_row.get_children():
		c.queue_free()
	track_buttons.clear()
	var label := Label.new()
	label.text = "Tracks"
	label.modulate = Color(1, 1, 1, 0.7)
	tracks_row.add_child(label)
	if stem_players.is_empty():
		var hint := Label.new()
		hint.text = "No stems for this song. Run stem-splitter/split_stems.bat to separate drums, bass, vocals and other."
		hint.modulate = Color(1, 1, 1, 0.5)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tracks_row.add_child(hint)
		set_wave_track("")
		return
	var names: Array[String] = ["mix"]
	names.append_array(stem_players.keys())
	for name in names:
		var b := _button(tracks_row, name.capitalize(), func(): pass)
		b.icon = _icon("track_" + name)
		b.toggle_mode = true
		b.tooltip_text = "Hear the %s on or off" % ("full song" if name == "mix" else name)
		b.toggled.connect(func(on): set_track_on(name, on))
		track_buttons[name] = b
		set_track_on(name, name == "mix")
	_sep(tracks_row)
	var wave_names: Array[String] = ["Off"]
	for n in stems.envelope_names():
		wave_names.append(n.capitalize())
	wave_option = _option(tracks_row, "Waveform", wave_names, func(i):
		set_wave_track("" if i == 0 else stems.envelope_names()[i - 1]))
	var default_wave := "drums" if stems.envelopes.has("drums") else ("mix" if stems.envelopes.has("mix") else "")
	if default_wave != "":
		wave_option.select(stems.envelope_names().find(default_wave) + 1)
	set_wave_track(default_wave)
	_sep(tracks_row)
	tempo_button = MenuButton.new()
	tempo_button.text = "Detected tempo"
	tempo_button.icon = _icon("track_wave")
	tempo_button.flat = false
	tempo_button.focus_mode = Control.FOCUS_NONE
	tempo_button.tooltip_text = "Tempos found in the drums. Detection can pick half, double or 2/3 of the real tempo: try the candidates and keep the one where the click matches the song."
	var menu := tempo_button.get_popup()
	for i in stems.tempo_candidates.size():
		var c: Dictionary = stems.tempo_candidates[i]
		menu.add_item("%.1f BPM   (offset %.3f s)%s" % [c.bpm, c.offset, "   best match" if i == 0 else ""], i)
	if not stems.tempo_candidates.is_empty():
		menu.add_separator()
	menu.add_item("Double the current BPM", 100)
	menu.add_item("Halve the current BPM", 101)
	menu.id_pressed.connect(_on_tempo_menu)
	tracks_row.add_child(tempo_button)


func open_chart(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		_set_message("Could not open %s." % path.get_file())
		return false
	var loaded := ChartDraft.from_memon_text(f.get_as_text(), DIFFS[diff_option.selected], path)
	if loaded == null:
		_set_message("%s did not load: %s" % [path.get_file(), ChartDraft.last_error])
		return false
	clock.pause()
	draft = loaded
	timeline.draft = draft
	board.draft = draft
	timeline.clear_selection()
	save_path = path
	dirty = false
	_sync_fields_from_draft()
	if draft.audio_file != "":
		var a := path.get_base_dir().path_join(draft.audio_file)
		if FileAccess.file_exists(a):
			load_audio(a)
	_queue_click()
	_seek_beat(0.0)
	_set_message("Opened %s (%s, %d notes)." % [path.get_file(), draft.difficulty, draft.notes.size()])
	return true


func save() -> void:
	if save_path == "":
		_ask_save_path()
		return
	save_to(save_path)


func save_to(path: String) -> bool:
	if audio_path != "" and audio_path.get_base_dir() != path.get_base_dir():
		_message = "Note: keep %s in the same folder as the chart so the game finds it. " % audio_path.get_file()
	else:
		_message = ""
	var text := draft.to_memon_text()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_set_message("Could not write %s (%s)." % [path, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(text)
	f.close()
	save_path = path
	dirty = false
	var check := MemonLoader.new()
	if check.parse(text, path) == null:
		_set_message(_message + "Saved, but the game will not load it yet: " + check.error)
	else:
		_set_message(_message + "Saved %s (%s, %d notes)." % [path.get_file(), draft.difficulty, draft.notes.size()])
	return true


func _ask_save_path() -> void:
	if audio_path != "":
		save_dialog.current_dir = audio_path.get_base_dir()
		save_dialog.current_file = audio_path.get_file().get_basename() + ".memon"
	save_dialog.popup_centered_ratio(0.7)


func _play_test() -> void:
	if draft.notes.is_empty():
		_set_message("Record some notes first.")
		return
	if save_path == "" or dirty:
		if save_path == "":
			_ask_save_path()
			_set_message("Save the chart first, then press Play test again.")
			return
		save_to(save_path)
	clock.pause()
	PlayScene.open(get_tree(), save_path, draft.difficulty, false)


func _to_menu() -> void:
	if dirty and not _leave_armed:
		_leave_armed = true
		_set_message("You have unsaved changes. Press Menu again to leave without saving.")
		return
	clock.pause()
	get_tree().change_scene_to_file(START_MENU)


# ---- Fields ----------------------------------------------------------------

func _sync_fields_from_draft() -> void:
	title_edit.text = draft.title
	artist_edit.text = draft.artist
	level_spin.set_value_no_signal(draft.level)
	bpm_spin.set_value_no_signal(draft.bpm())
	offset_spin.set_value_no_signal(draft.offset)
	var d := DIFFS.find(draft.difficulty)
	if d != -1:
		diff_option.select(d)


func _tap_bpm() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if not _taps.is_empty() and now - _taps[-1] > 2.0:
		_taps.clear()
	_taps.append(now)
	if _taps.size() > 9:
		_taps.pop_front()
	if _taps.size() >= 4:
		var bpm := 60.0 * (_taps.size() - 1) / (_taps[-1] - _taps[0])
		bpm_spin.value = snappedf(bpm, 0.5)
		_set_message("Tapped %.1f BPM from %d taps. Keep tapping to refine." % [bpm, _taps.size()])
	else:
		_set_message("Tap along to the beat (%d of at least 4)." % _taps.size())


func _queue_click() -> void:
	_click_dirty = true
	_click_timer = 0.3


func _rebuild_click() -> void:
	_click_dirty = false
	var length := music.stream.get_length() if music.stream != null else \
		maxf(DEFAULT_LENGTH, draft.timing().beat_to_seconds(draft.last_beat() + 16.0))
	var was := clock.playing
	var t := clock.now()
	if was:
		clock.pause()
	click.stream = Metronome.build(draft.timing(), length)
	click.volume_db = 0.0 if click_button.button_pressed else -80.0
	if was:
		clock.seek(t)
		clock.play()


func _mark_dirty() -> void:
	dirty = true
	_leave_armed = false
	timeline.queue_redraw()


func _set_message(text: String) -> void:
	_message = text


func _refresh_key_labels() -> void:
	var labels: Array[String] = []
	for i in PanelGrid.COUNT:
		labels.append(input.key_map.short_label_for(i))
	board.key_labels = labels
	timeline.key_labels = labels


func _refresh_status() -> void:
	var timing := draft.timing()
	var t := clock.now() if clock.playing else timing.beat_to_seconds(timeline.playhead_beat)
	var beat := timeline.playhead_beat
	var bar := int(floor(beat / 4.0)) + 1
	var sel := timeline.selected_ids().size()
	var state := "Recording" if recording and clock.playing else ("Playing" if clock.playing else "Paused")
	var grid := "grid 1/%d, snap %s" % [timeline.grid_div, "on" if timeline.snap_enabled else "off"]
	status.text = "%s   %d:%05.2f   bar %d beat %.2f   %s   %d notes   %d selected   %s\n%s" % [
		state, int(t) / 60, fmod(maxf(t, 0.0), 60.0), bar, fposmod(beat, 4.0) + 1.0, grid,
		draft.notes.size(), sel, "unsaved" if dirty else "saved", _message]


# ---- UI construction -------------------------------------------------------

func _build_ui() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.05)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	tabs = TabContainer.new()
	margin.add_child(tabs)
	var col := VBoxContainer.new()
	col.name = "Recorder"
	col.add_theme_constant_override("separation", 8)
	tabs.add_child(col)
	tabs.add_child(_build_how_to())

	# Row 1: files, edit and song info
	var row1 := _flow(col)
	_icon_button(row1, "menu", "Back to the menu", _to_menu)
	_icon_button(row1, "open_song", "Open a song (mp3, ogg or wav)", func(): open_audio_dialog.popup_centered_ratio(0.7))
	_icon_button(row1, "open_chart", "Open a chart (.memon)", func(): open_chart_dialog.popup_centered_ratio(0.7))
	_icon_button(row1, "save", "Save (Ctrl+S)", save)
	_icon_button(row1, "save_as", "Save as a new file", _ask_save_path)
	_icon_button(row1, "play_test", "Play test: save and play this chart", _play_test)
	_sep(row1)
	_icon_button(row1, "undo", "Undo (Ctrl+Z)", _undo)
	_icon_button(row1, "redo", "Redo (Ctrl+Y)", _redo)
	_icon_button(row1, "quantize", "Quantize: move notes onto the grid, the selection or all if nothing is selected (Ctrl+Q)", _quantize)
	_icon_button(row1, "zoom_out", "Zoom out (Ctrl+wheel)", func(): timeline.zoom_by(1.0 / 1.4, timeline.size.x * 0.5))
	_icon_button(row1, "zoom_in", "Zoom in (Ctrl+wheel)", func(): timeline.zoom_by(1.4, timeline.size.x * 0.5))
	_sep(row1)
	title_edit = _line(row1, "Title", 180, func(t): draft.title = t; _mark_dirty())
	artist_edit = _line(row1, "Artist", 140, func(t): draft.artist = t; _mark_dirty())
	diff_option = OptionButton.new()
	for d in DIFFS:
		diff_option.add_item(d)
	diff_option.select(DIFFS.find("EXT"))
	diff_option.focus_mode = Control.FOCUS_NONE
	diff_option.tooltip_text = "Difficulty this chart saves as"
	diff_option.item_selected.connect(func(i):
		draft.difficulty = DIFFS[i]
		if draft.other_charts.has(DIFFS[i]):
			_set_message("This file already has %s; saving will replace it with this chart." % DIFFS[i])
		_mark_dirty())
	row1.add_child(diff_option)
	level_spin = _spin(row1, "Level", 1, 15, 1, func(v): draft.level = int(v); _mark_dirty())

	# Row 2: transport and timing
	var row2 := _flow(col)
	_icon_button(row2, "play_from_start", "Play from the start", play_from_start)
	play_button = _icon_button(row2, "play", "Play from the playhead (Space)", toggle_play)
	record_button = _icon_button(row2, "record", "Record on/off (Ctrl+R). Then press the panel keys while it plays.",
		func(): set_recording(not recording))
	record_button.toggle_mode = true
	_sep(row2)
	speed_option = _option(row2, "Speed", ["100%", "75%", "50%"], func(i): clock.set_speed(SPEEDS[i]))
	var names: Array[String] = []
	for d in BREAKDOWNS:
		names.append("1 beat" if d == 1 else "1/%d beat" % d)
	snap_option = _option(row2, "Grid", names, func(i): set_breakdown(BREAKDOWNS[i]))
	snap_option.tooltip_text = "How each beat is broken down for snapping. 1/3, 1/6, 1/12 and 1/24 are triplets."
	snap_option.select(BREAKDOWNS.find(4))
	snap_button = _icon_button(row2, "snap", "Snap to grid on/off (G)", func(): set_snap(snap_button.button_pressed))
	snap_button.toggle_mode = true
	snap_button.set_pressed_no_signal(true)
	grid_button = _icon_button(row2, "show_grid", "Show or hide the beat lines (B)", func(): set_show_grid(grid_button.button_pressed))
	grid_button.toggle_mode = true
	grid_button.set_pressed_no_signal(true)
	bpm_spin = _spin(row2, "BPM", 20, 400, 0.01, func(v):
		draft.set_bpm(v)
		_queue_click()
		_mark_dirty())
	_icon_button(row2, "tap", "Tap BPM: click along to the beat", _tap_bpm)
	offset_spin = _spin(row2, "Offset s", -10, 30, 0.001, func(v):
		draft.offset = v
		_queue_click()
		_mark_dirty())
	latency_spin = _spin(row2, "Key delay ms", -200, 300, 1, func(_v): pass)
	click_button = _icon_button(row2, "click", "Metronome click on/off", func():
		click.volume_db = 0.0 if click_button.button_pressed else -80.0)
	click_button.toggle_mode = true
	click_button.button_pressed = true
	holds_check = _check(row2, "Holds", true, func(_on): pass)
	holds_check.tooltip_text = "Record a hold when a key is held for half a beat or more"

	# Row 3: stems (filled in when a song is loaded)
	tracks_row = _flow(col)

	# Body: board and timeline (stacked on tall screens)
	body = BoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	col.add_child(body)
	board = RecorderBoard.new()
	board.custom_minimum_size = Vector2(260, 260)
	body.add_child(board)
	timeline = ChartTimelineView.new()
	timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	timeline.size_flags_vertical = Control.SIZE_EXPAND_FILL
	timeline.custom_minimum_size = Vector2(300, 260)
	timeline.seek_requested.connect(_seek_beat)
	timeline.seek_started.connect(_on_seek_started)
	timeline.seek_finished.connect(_on_seek_finished)
	timeline.changed.connect(_mark_dirty)
	body.add_child(timeline)

	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(status)

	input = PanelInput.new()
	input.use_saved_keys = true
	input.board = board
	add_child(input)
	input.panel_pressed.connect(_on_panel_pressed)
	input.panel_released.connect(_on_panel_released)

	music = AudioStreamPlayer.new()
	add_child(music)
	click = AudioStreamPlayer.new()
	add_child(click)

	open_audio_dialog = _dialog(FileDialog.FILE_MODE_OPEN_FILE, ["*.mp3, *.ogg, *.wav ; Audio"], func(p): load_audio(p))
	open_chart_dialog = _dialog(FileDialog.FILE_MODE_OPEN_FILE, ["*.memon ; memon chart"], func(p): open_chart(p))
	save_dialog = _dialog(FileDialog.FILE_MODE_SAVE_FILE, ["*.memon ; memon chart"], func(p): save_to(p))

	resized.connect(_on_resized)
	_on_resized()


const HOW_TO := """[b]Getting a song ready[/b]
1. Open a song (mp3, ogg or wav) with the song button, or pick "Chart this song" on the start menu.
2. Optional: run stem-splitter/split_stems.bat first. The Tracks row then lets you hear the full mix or any single track, shows a track's waveform under the ruler (yellow ticks are detected hits), and offers Detected tempo.
3. Set the BPM and Offset so the metronome click lines up with the beat. Use Detected tempo, Tap BPM, or type them. If the click drifts, try another detected tempo, or double or halve it.

[b]Recording[/b]
- Record (Ctrl+R) arms recording. Play (Space) plays from the playhead; the button left of it plays from the start.
- Press the panel keys (or touch the board) along with the music. Holding a key for half a beat or more records a hold (turn off Holds to record taps only).
- Speed 75% or 50% slows the song down without changing its pitch.
- Drag the red playhead, the ruler or the waveform to jump anywhere. If it is playing, it carries on from where you let go.

[b]Grid and snapping[/b]
- Grid sets how each beat is broken down: 1 beat down to 1/32. 1/3, 1/6, 1/12 and 1/24 are for triplets.
- Magnet (G) turns snapping on or off. With it off, notes go exactly where you put them.
- Dots (B) shows or hides the beat lines. Bar lines always show.
- Wand (Ctrl+Q) quantizes: moves notes onto the grid (the selection, or all notes if nothing is selected).

[b]Editing on the timeline[/b]
- Click empty space to add a note. While paused, a panel key adds a note at the playhead.
- Click a note to select it. Shift+click adds or removes notes. Drag a box over empty space to select a group (hold Shift to keep the current selection). Ctrl+A selects all, Esc clears.
- Drag a selected note to move the whole selection. Left/Right moves it one grid step, Up/Down one panel.
- Right click deletes a note, or the whole selection if the note is part of it. Delete also works.
- [ and ] shorten or lengthen holds. T changes which cell a hold's tail sits on.
- Ctrl+C copies the selection; Ctrl+V pastes it at the playhead.
- Ctrl+Z undo, Ctrl+Y redo. Mouse wheel scrolls; Ctrl+wheel zooms (or use the zoom buttons).

[b]Saving[/b]
- Save (Ctrl+S) writes a .memon chart. Keep it in the same folder as its song so the game finds it.
- Play test saves and plays the chart in the game.
- Key delay ms shifts recorded notes earlier if your presses land late.
"""


func _build_how_to() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "How to"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("line_separation", 4)
	text.text = HOW_TO
	scroll.add_child(text)
	return scroll


func _on_resized() -> void:
	if body != null:
		body.vertical = size.x < size.y


func _flow(parent: Control) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 8)
	f.add_theme_constant_override("v_separation", 6)
	parent.add_child(f)
	return f


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _icon(name: String) -> Texture2D:
	if not _icons.has(name):
		_icons[name] = load("res://assets/icons/%s.svg" % name)
	return _icons[name]


## Square button with a Tabler icon (MIT, assets/icons) and a tooltip.
func _icon_button(parent: Control, icon_name: String, tip: String, cb: Callable) -> Button:
	var b := _button(parent, "", cb)
	b.icon = _icon(icon_name)
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(40, 36)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return b


func _sep(parent: Control) -> void:
	var v := VSeparator.new()
	v.custom_minimum_size.x = 8
	parent.add_child(v)


func _labelled(parent: Control, text: String) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = text
	l.modulate = Color(1, 1, 1, 0.7)
	box.add_child(l)
	parent.add_child(box)
	return box


func _line(parent: Control, text: String, width: float, cb: Callable) -> LineEdit:
	var box := _labelled(parent, text)
	var e := LineEdit.new()
	e.custom_minimum_size.x = width
	e.text_changed.connect(cb)
	e.text_submitted.connect(func(_t): e.release_focus())
	box.add_child(e)
	return e


func _spin(parent: Control, text: String, lo: float, hi: float, step: float, cb: Callable) -> SpinBox:
	var box := _labelled(parent, text)
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size.x = 96
	s.value_changed.connect(cb)
	s.get_line_edit().text_submitted.connect(func(_t): s.get_line_edit().release_focus())
	box.add_child(s)
	return s


func _option(parent: Control, text: String, items: Array, cb: Callable) -> OptionButton:
	var box := _labelled(parent, text)
	var o := OptionButton.new()
	for it in items:
		o.add_item(it)
	o.focus_mode = Control.FOCUS_NONE
	o.item_selected.connect(cb)
	box.add_child(o)
	return o


func _check(parent: Control, text: String, on: bool, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(cb)
	parent.add_child(c)
	return c


func _dialog(mode: int, filters: Array, cb: Callable) -> FileDialog:
	var d := FileDialog.new()
	d.file_mode = mode
	d.access = FileDialog.ACCESS_FILESYSTEM
	# Native dialogs on PC; on Android Godot's own dialog, which can browse
	# shared storage once file access is allowed.
	d.use_native_dialog = not OS.has_feature("android")
	d.filters = PackedStringArray(filters)
	d.file_selected.connect(cb)
	add_child(d)
	return d
