extends Control
## Main scene: pick a chart to play, chart a new song, set the audio offset,
## or open the touch test (which also holds the keyboard remapping).
## Songs and charts come from SongLibrary (bundled charts plus the private
## songs folder next to the exe).
const TOUCH_TEST := "res://scenes/touch_test.tscn"
const RECORDER := "res://scenes/recorder/recorder.tscn"
const OFFSET_STEP := 5

@onready var chart_list: VBoxContainer = %ChartList
@onready var autoplay_check: CheckBox = %AutoplayCheck
@onready var offset_label: Label = %OffsetLabel

var settings := GameSettings.new()


func _ready() -> void:
	settings.load_from()
	autoplay_check.button_pressed = settings.autoplay
	autoplay_check.toggled.connect(func(on: bool):
		settings.autoplay = on
		settings.save())
	%OffsetDown.pressed.connect(_change_offset.bind(-OFFSET_STEP))
	%OffsetUp.pressed.connect(_change_offset.bind(OFFSET_STEP))
	%TouchTestButton.pressed.connect(func(): get_tree().change_scene_to_file(TOUCH_TEST))
	%RecorderButton.pressed.connect(func(): get_tree().change_scene_to_file(RECORDER))
	%SongsFolderButton.pressed.connect(_open_songs_folder)
	%Hint.text = "Pick a chart. Your songs folder: %s" % ProjectSettings.globalize_path(SongLibrary.songs_dir())
	_refresh_offset()
	_fill_charts()


## Every .memon file the song library finds (bundled charts first).
static func chart_files() -> PackedStringArray:
	var lib := SongLibrary.new()
	lib.scan()
	return lib.charts


func _fill_charts() -> void:
	for c in chart_list.get_children():
		c.queue_free()
	var lib := SongLibrary.new()
	lib.scan()
	for path in lib.charts:
		var loader := MemonLoader.new()
		var song := loader.load_path(path)
		if song == null:
			var bad := Button.new()
			bad.text = "%s: %s" % [path.get_file(), loader.error]
			bad.disabled = true
			bad.clip_text = true
			_style(bad)
			chart_list.add_child(bad)
			continue
		for diff in song.difficulty_names():
			var b := Button.new()
			var title := song.title if song.title != "" else path.get_file().get_basename()
			b.text = "%s   %s %s" % [title, diff, song.charts[diff].level]
			b.pressed.connect(_play.bind(path, diff))
			_style(b)
			chart_list.add_child(b)
	for audio in lib.uncharted:
		var b := Button.new()
		b.text = "Chart this song:  %s" % audio.get_file().get_basename()
		b.modulate = Color(0.75, 0.9, 1.0)
		b.pressed.connect(_chart_song.bind(audio))
		_style(b)
		chart_list.add_child(b)


func _chart_song(audio_path: String) -> void:
	ChartRecorder.pending_audio = audio_path
	get_tree().change_scene_to_file(RECORDER)


func _open_songs_folder() -> void:
	var dir := ProjectSettings.globalize_path(SongLibrary.songs_dir())
	DirAccess.make_dir_recursive_absolute(dir)
	OS.shell_open(dir)


func _style(b: Button) -> void:
	b.custom_minimum_size = Vector2(0, 64)
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 28)


func _play(path: String, diff: String) -> void:
	PlayScene.open(get_tree(), path, diff, autoplay_check.button_pressed)


func _change_offset(delta: int) -> void:
	settings.offset_ms = clampi(settings.offset_ms + delta, -300, 300)
	settings.save()
	_refresh_offset()


func _refresh_offset() -> void:
	offset_label.text = "%+d ms" % settings.offset_ms


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().quit()
