class_name Neon
extends RefCounted
## The game's look: a cyberpunk take on the 4x4 panel cabinet. Neon cyan and
## magenta on near-black, panels with cut corners and a soft glow, techno
## fonts (Orbitron for headings and numbers, Rajdhani for text; both SIL OFL).

const BG := Color("05060d")
const PANEL := Color("0a1022")
const PANEL_HI := Color("142045")
const CYAN := Color("22e6ff")
const MAGENTA := Color("ff2bd6")
const YELLOW := Color("ffe14d")
const RED := Color("ff3355")
const GREEN := Color("39ff88")
const TEXT := Color("e6f7ff")
const DIM := Color(0.62, 0.76, 0.88, 0.65)

const FONT_BODY := "res://assets/fonts/Rajdhani-SemiBold.ttf"
const FONT_BOLD := "res://assets/fonts/Rajdhani-Bold.ttf"
const FONT_DISPLAY := "res://assets/fonts/Orbitron.ttf"

static var _theme: Theme
static var _fonts := {}


static func font(path: String) -> Font:
	if not _fonts.has(path):
		var f: Font = load(path)
		if f is FontFile:
			# Distance-field rendering keeps text sharp at any size and while
			# tiles scale during animations.
			f.multichannel_signed_distance_field = true
			f.msdf_pixel_range = 12
			f.generate_mipmaps = true
		if path == FONT_DISPLAY and f != null:
			# Orbitron is a variable font: use its bold weight.
			var v := FontVariation.new()
			v.base_font = f
			v.variation_opentype = {"wght": 700}
			f = v
		_fonts[path] = f
	return _fonts[path]


static func display_font() -> Font:
	return font(FONT_DISPLAY)


static func body_font() -> Font:
	return font(FONT_BODY)


static func bold_font() -> Font:
	return font(FONT_BOLD)


## Corner points of a rectangle with its top-left and bottom-right corners cut.
static func chamfer(r: Rect2, cut: float) -> PackedVector2Array:
	cut = minf(cut, minf(r.size.x, r.size.y) * 0.4)
	var a := r.position
	var b := r.end
	return PackedVector2Array([
		Vector2(a.x + cut, a.y), Vector2(b.x, a.y), Vector2(b.x, b.y - cut),
		Vector2(b.x - cut, b.y), Vector2(a.x, b.y), Vector2(a.x, a.y + cut)])


## Fills and outlines a cut-corner panel with a glow (0 = none, 1 = strong).
static func draw_panel(ci: CanvasItem, r: Rect2, accent: Color, fill: Color,
		glow: float = 0.5, cut: float = -1.0, width: float = 2.0) -> void:
	if cut < 0.0:
		cut = minf(r.size.x, r.size.y) * 0.14
	var pts := chamfer(r, cut)
	ci.draw_colored_polygon(pts, fill)
	var loop := pts.duplicate()
	loop.append(pts[0])
	for k in range(3, 0, -1):
		if glow <= 0.0:
			break
		ci.draw_polyline(loop, Color(accent, 0.10 * glow * (4 - k)), width + k * 4.0, true)
	ci.draw_polyline(loop, accent, width, true)


## App-wide theme, applied to the root window by the NeonUI autoload.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 20

	var normal := _box(PANEL, Color(CYAN, 0.55))
	var hover := _box(PANEL_HI, CYAN, 8)
	var pressed := _box(Color(CYAN, 0.28), CYAN, 10)
	var disabled := _box(Color(PANEL, 0.6), Color(DIM, 0.3))
	var focus := StyleBoxEmpty.new()
	for type in ["Button", "OptionButton", "MenuButton", "CheckBox", "CheckButton"]:
		var flat: bool = type == "CheckBox" or type == "CheckButton"
		t.set_stylebox("normal", type, StyleBoxEmpty.new() if flat else normal)
		t.set_stylebox("hover", type, StyleBoxEmpty.new() if flat else hover)
		t.set_stylebox("pressed", type, StyleBoxEmpty.new() if flat else pressed)
		t.set_stylebox("hover_pressed", type, StyleBoxEmpty.new() if flat else pressed)
		t.set_stylebox("disabled", type, StyleBoxEmpty.new() if flat else disabled)
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_hover_color", type, CYAN)
		t.set_color("font_pressed_color", type, Color.WHITE)
		t.set_color("font_hover_pressed_color", type, Color.WHITE)
		t.set_color("font_disabled_color", type, DIM)
		t.set_color("icon_normal_color", type, TEXT)
		t.set_color("icon_hover_color", type, CYAN)
		t.set_color("icon_pressed_color", type, Color.WHITE)
		t.set_color("icon_hover_pressed_color", type, Color.WHITE)
	for type in ["LineEdit"]:
		t.set_stylebox("normal", type, _box(Color("060a16"), Color(CYAN, 0.35)))
		t.set_stylebox("focus", type, _box(Color("060a16"), MAGENTA, 6))
		t.set_stylebox("read_only", type, _box(Color("060a16"), Color(DIM, 0.3)))
		t.set_color("font_color", type, TEXT)
		t.set_color("caret_color", type, MAGENTA)
		t.set_color("selection_color", type, Color(MAGENTA, 0.35))
	t.set_color("font_color", "Label", TEXT)
	var popup := _box(Color("070b18"), Color(CYAN, 0.6), 10)
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("hover", "PopupMenu", _box(Color(CYAN, 0.22), Color(0, 0, 0, 0)))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_stylebox("panel", "PanelContainer", _box(Color(PANEL, 0.85), Color(CYAN, 0.35)))
	t.set_stylebox("panel", "TabContainer", StyleBoxEmpty.new())
	t.set_stylebox("tab_selected", "TabContainer", _box(PANEL_HI, MAGENTA, 6))
	t.set_stylebox("tab_unselected", "TabContainer", _box(PANEL, Color(CYAN, 0.3)))
	t.set_stylebox("tab_hovered", "TabContainer", _box(PANEL_HI, CYAN))
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_color("font_unselected_color", "TabContainer", DIM)
	t.set_color("font_hovered_color", "TabContainer", CYAN)
	var sep := StyleBoxLine.new()
	sep.color = Color(CYAN, 0.25)
	sep.vertical = true
	t.set_stylebox("separator", "VSeparator", sep)
	_theme = t
	return t


static func _box(bg: Color, border: Color, shadow: int = 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.border_color = border
	b.set_border_width_all(2)
	b.set_content_margin_all(6)
	b.content_margin_left = 10
	b.content_margin_right = 10
	b.corner_detail = 1
	if shadow > 0:
		b.shadow_color = Color(border, 0.35)
		b.shadow_size = shadow
	return b
