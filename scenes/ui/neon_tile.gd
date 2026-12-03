class_name NeonTile
extends Control
## One square of a 4x4 menu grid: a cut-corner neon panel with an optional
## icon, a title, a small subtitle and a coloured badge. Text sits in normal
## layout (a VBox inside a margin), wraps and clips, so it never overlaps.
## Works with touch, mouse and the panel keys (via TileGrid).

signal pressed

var title := "":
	set(v):
		title = v
		if _title:
			_title.text = v
			_title.visible = v != ""
var subtitle := "":
	set(v):
		subtitle = v
		if _sub:
			_sub.text = v
			_sub.visible = v != ""
var badge := "":
	set(v):
		badge = v
		if _badge:
			_badge.text = v
			_badge.visible = v != ""
var icon: Texture2D:
	set(v):
		icon = v
		if _icon:
			_icon.texture = v
			_icon.visible = v != null
var accent := Neon.CYAN:
	set(v):
		accent = v
		if _badge:
			_badge.add_theme_color_override("font_color", v)
		queue_redraw()
var selected := false:
	set(v):
		selected = v
		queue_redraw()
var disabled := false:
	set(v):
		disabled = v
		if _box:
			_box.modulate.a = 0.35 if v else 1.0
		queue_redraw()
## Phase of the idle glow wave; TileGrid sets it so the wave runs diagonally.
var wave_phase := 0.0
## Empty tiles keep their place in the grid but show only a faint frame.
var blank := false:
	set(v):
		blank = v
		if _box:
			_box.visible = not v
		queue_redraw()

var _box: VBoxContainer
var _icon: TextureRect
var _title: Label
var _sub: Label
var _badge: Label
var _hover := false
var _down := false
var _flash := 0.0
# Eased state: each value moves linearly towards its target and is drawn
# through an ease-in-out curve, so every change starts and ends softly.
var _hover_v := 0.0
var _down_v := 0.0
var _sel_v := 0.0
const STATE_SECONDS := 0.18
var _tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)
	_box = VBoxContainer.new()
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_theme_constant_override("separation", 2)
	margin.add_child(_box)
	_icon = TextureRect.new()
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_icon)
	_title = _label(Neon.bold_font())
	_sub = _label(Neon.body_font())
	_sub.add_theme_color_override("font_color", Neon.DIM)
	_badge = _label(Neon.display_font())
	resized.connect(_fit)
	mouse_entered.connect(func(): _hover = true; queue_redraw())
	mouse_exited.connect(func(): _hover = false; _down = false; queue_redraw())
	# Apply values set before the tile entered the tree.
	title = title
	subtitle = subtitle
	badge = badge
	icon = icon
	accent = accent
	blank = blank
	disabled = disabled
	_fit()
	set_process(true)


func _label(f: Font) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", f)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	_box.add_child(l)
	return l


## Scales text and padding with the tile, keeping everything inside it.
func _fit() -> void:
	if _box == null:
		return
	var s := minf(size.x, size.y)
	var pad := int(s * 0.10)
	var margin: MarginContainer = _box.get_parent()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, pad)
	_title.add_theme_font_size_override("font_size", int(clampf(s * 0.135, 12, 34)))
	_sub.add_theme_font_size_override("font_size", int(clampf(s * 0.095, 10, 22)))
	_badge.add_theme_font_size_override("font_size", int(clampf(s * 0.085, 9, 20)))
	_title.max_lines_visible = 3 if icon == null else 2
	_sub.max_lines_visible = 2
	_badge.max_lines_visible = 2
	_icon.custom_minimum_size = Vector2(0, s * (0.30 if title != "" else 0.5))


## Briefly lights the tile, as when it is pressed by a panel key.
func flash() -> void:
	_flash = 1.0


## Entrance: fades and scales in after `delay`, overshooting slightly
## (ease-out-back), like panels lighting up in a wave across the board.
func appear(delay: float = 0.0) -> void:
	if _tween:
		_tween.kill()
	pivot_offset = size * 0.5
	scale = Vector2(0.82, 0.82)
	modulate.a = 0.0
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.28).set_delay(delay) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.36).set_delay(delay) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	var step := delta / STATE_SECONDS
	_hover_v = move_toward(_hover_v, 1.0 if _hover else 0.0, step)
	_down_v = move_toward(_down_v, 1.0 if _down else 0.0, step * 1.6)
	_sel_v = move_toward(_sel_v, 1.0 if selected else 0.0, step)
	_flash = maxf(_flash - delta * 2.5, 0.0)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if disabled or blank:
		return
	var down := false
	var up := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		down = event.pressed
		up = not event.pressed
	elif event is InputEventScreenTouch:
		down = event.pressed
		up = not event.pressed
	if down:
		_down = true
		queue_redraw()
		accept_event()
	elif up and _down:
		_down = false
		queue_redraw()
		accept_event()
		if Rect2(Vector2.ZERO, size).has_point(event.position):
			activate()


## Same as being tapped.
func activate() -> void:
	if disabled or blank:
		return
	flash()
	pressed.emit()


func _draw() -> void:
	var r := Rect2(Vector2(3, 3), size - Vector2(6, 6))
	var now := Time.get_ticks_msec() / 1000.0
	# Idle: a slow breathing glow that ripples diagonally across the grid.
	var idle := 0.5 + 0.5 * sin(now * 1.4 - wave_phase)
	if blank:
		Neon.draw_panel(self, r, Color(Neon.CYAN, 0.07 + 0.05 * idle), Color(Neon.PANEL, 0.45), 0.0)
		return
	var h := ease(_hover_v, -2.0)
	var d := ease(_down_v, -2.0)
	var sel := ease(_sel_v, -2.0)
	var fl := ease(_flash, 2.0)
	var lit := maxf(maxf(h, sel), d)
	var dim := 0.35 if disabled else 1.0
	var edge := Color(accent, (0.45 + 0.15 * idle + 0.4 * lit) * dim)
	var fill := Neon.PANEL.lerp(Neon.PANEL_HI, maxf(h, sel))
	fill = fill.lerp(Color(accent, 0.45), maxf(d * 0.6, fl * 0.7))
	var pulse := 0.5 + 0.5 * sin(now * 3.0)
	var glow := (0.25 + 0.15 * idle + 0.35 * h + sel * (0.6 + 0.3 * pulse)) * dim
	Neon.draw_panel(self, r, edge, fill, glow, -1.0, 2.0 + sel)
	if sel > 0.01:
		# A second, magenta inner frame eases in around the chosen tile.
		var inner := r.grow(-minf(r.size.x, r.size.y) * (0.10 - 0.04 * sel))
		var pts := Neon.chamfer(inner, minf(inner.size.x, inner.size.y) * 0.12)
		pts.append(pts[0])
		draw_polyline(pts, Color(Neon.MAGENTA, 0.85 * sel), 2.0, true)
