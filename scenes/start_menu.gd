extends Control
## Main scene: pick a chart to play, set the audio offset, or open the touch
## test (which also holds the keyboard remapping).

const CHART_DIRS: Array[String] = ["res://charts", "res://import"]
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
	_refresh_offset()
	_fill_charts()


## Every .memon file in the bundled charts folder, then the private import/
## folder (ignored by git, see CLAUDE.md content rules).
static func chart_files() -> PackedStringArray:
	var out := PackedStringArray()
	for dir in CHART_DIRS:
		if not DirAccess.dir_exists_absolute(dir):
			continue
		var files := Array(DirAccess.get_files_at(dir))
		files.sort()
		for f in files:
			if f.ends_with(".memon"):
				out.append(dir.path_join(f))
	return out


func _fill_charts() -> void:
	for c in chart_list.get_children():
		c.queue_free()
	for path in chart_files():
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
