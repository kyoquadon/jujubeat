extends Control
## Player settings on the 4x4 grid. The header loops a live marker preview.
##    0 MARKER     1 SPEED -   2 SPEED      3 SPEED +
##    4 OFFSET -   5 OFFSET    6 OFFSET +   7 CALIBRATE
##    8 AUTOPLAY   9 KEYS      10           11
##   12 RESET     13          14           15 BACK

const START_MENU := "res://scenes/start_menu.tscn"
const TOUCH_TEST := "res://scenes/touch_test.tscn"
const CALIBRATION := "res://scenes/calibration.tscn"
const ICONS := "res://assets/icons/ui/"
const OFFSET_STEP := 5
const OFFSET_LIMIT := 300

var settings := GameSettings.new()
var grid: TileGrid
var preview: MarkerPreview
var body: BoxContainer
var _reset_armed := 0.0


func _ready() -> void:
	settings.load_from()
	_build()
	refresh(true)


func refresh(animate := false) -> void:
	grid.clear()
	grid.set_tile(0, "MARKER", MarkerSkin.display_name(settings.marker_style), "TAP TO CHANGE",
		_icon("marker"), Neon.MAGENTA)
	grid.set_tile(1, "", "", "SLOWER", _icon("minus")).disabled = settings.marker_lead_ms >= GameSettings.LEAD_MAX
	grid.set_tile(2, "%.2f s" % (settings.marker_lead_ms / 1000.0), "marker lead", "", _icon("speed"), Neon.YELLOW)
	grid.set_tile(3, "", "", "FASTER", _icon("plus")).disabled = settings.marker_lead_ms <= GameSettings.LEAD_MIN
	grid.set_tile(4, "", "", "EARLIER", _icon("minus")).disabled = settings.offset_ms <= -OFFSET_LIMIT
	grid.set_tile(5, "%+d ms" % settings.offset_ms, "audio offset", "", _icon("offset"), Neon.YELLOW)
	grid.set_tile(6, "", "", "LATER", _icon("plus")).disabled = settings.offset_ms >= OFFSET_LIMIT
	grid.set_tile(7, "CALIBRATE", "tap to the beat", "", _icon("offset"), Neon.GREEN)
	var a := grid.set_tile(8, "AUTOPLAY", "", "ON" if settings.autoplay else "OFF", _icon("autoplay"),
		Neon.GREEN if settings.autoplay else Neon.CYAN)
	a.selected = settings.autoplay
	grid.set_tile(9, "KEYS", "touch test and mapping", "", _icon("touch"))
	grid.set_tile(12, "RESET", "defaults", "", _icon("refresh"), Neon.RED)
	grid.set_tile(15, "BACK", "", "", _icon("back"), Neon.MAGENTA)
	preview.style = settings.marker_style
	preview.lead = settings.marker_lead_ms / 1000.0
	if animate:
		grid.cascade()


func _on_tile(i: int) -> void:
	match i:
		0:
			settings.marker_style = MarkerSkin.next_style(settings.marker_style)
			preview.restart()
		1: settings.marker_lead_ms = mini(settings.marker_lead_ms + GameSettings.LEAD_STEP, GameSettings.LEAD_MAX)
		3: settings.marker_lead_ms = maxi(settings.marker_lead_ms - GameSettings.LEAD_STEP, GameSettings.LEAD_MIN)
		4: settings.offset_ms = maxi(settings.offset_ms - OFFSET_STEP, -OFFSET_LIMIT)
		6: settings.offset_ms = mini(settings.offset_ms + OFFSET_STEP, OFFSET_LIMIT)
		8: settings.autoplay = not settings.autoplay
		7:
			get_tree().change_scene_to_file(CALIBRATION)
			return
		9:
			get_tree().change_scene_to_file(TOUCH_TEST)
			return
		12:
			var now := Time.get_ticks_msec() / 1000.0
			if now - _reset_armed >= 3.0:
				_reset_armed = now
				grid.tile(12).subtitle = "TAP AGAIN TO RESET"
				return
			var keep := settings.autoplay
			settings = GameSettings.new()
			settings.autoplay = keep
		15:
			get_tree().change_scene_to_file(START_MENU)
			return
		_:
			return
	settings.save()
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().change_scene_to_file(START_MENU)


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(NeonBackground.new())
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	body = BoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	margin.add_child(body)
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	body.add_child(header)
	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_override("font", Neon.display_font())
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Neon.CYAN)
	title.add_theme_color_override("font_shadow_color", Color(Neon.MAGENTA, 0.75))
	title.add_theme_constant_override("shadow_offset_x", 3)
	header.add_child(title)
	var note := Label.new()
	note.text = "Marker lead is how long a marker shows before you hit it. Longer is easier to read."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_color_override("font_color", Neon.DIM)
	note.add_theme_font_size_override("font_size", 15)
	header.add_child(note)
	preview = MarkerPreview.new()
	preview.custom_minimum_size = Vector2(150, 150)
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	header.add_child(preview)
	grid = TileGrid.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.custom_minimum_size = Vector2(280, 280)
	var keys := PanelKeyMap.new()
	keys.load_from()
	grid.key_map = keys
	grid.tile_pressed.connect(_on_tile)
	body.add_child(grid)
	resized.connect(_on_resized)
	_on_resized()


func _on_resized() -> void:
	if body == null:
		return
	var tall := size.y > size.x
	body.vertical = tall
	var header: Control = body.get_child(0)
	header.custom_minimum_size = Vector2(0, clampf(size.y * 0.22, 160, 320)) if tall \
		else Vector2(clampf(size.x * 0.3, 240, 440), 0)
	header.size_flags_vertical = Control.SIZE_FILL
	header.size_flags_horizontal = Control.SIZE_FILL


func _icon(name: String) -> Texture2D:
	return load(ICONS + name + ".svg")
