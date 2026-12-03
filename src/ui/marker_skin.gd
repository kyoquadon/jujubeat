class_name MarkerSkin
extends RefCounted
## Note marker styles. Every style draws an approach (p goes 0 -> 1 as the
## note's time arrives) and a judgement burst (age goes 0 -> 1).
##   orbit  - sprite sheets from assets/markers/orbit (original art)
##   neon   - a neon square that grows to fill the panel
##   pulse  - diamond brackets that close in, ringed by a glow

const STYLES: Array[String] = ["orbit", "neon", "pulse"]
const NAMES := {"orbit": "Orbit", "neon": "Neon square", "pulse": "Pulse"}
const ORBIT_DIR := "res://assets/markers/orbit/"
const BURST_SHEETS: Array[String] = ["perfect", "great", "good", "poor", "miss"]
const GRADE_COLORS: Array[Color] = [Neon.YELLOW, Neon.GREEN, Neon.CYAN, Neon.MAGENTA, Color(0.55, 0.3, 0.4)]

static var _sheets := {}   # name -> {tex, count, columns, size}


static func display_name(style: String) -> String:
	return NAMES.get(style, style.capitalize())


static func next_style(style: String) -> String:
	var i := STYLES.find(style)
	return STYLES[(i + 1) % STYLES.size()]


static func draw_approach(ci: CanvasItem, r: Rect2, p: float, style: String, hold := false) -> void:
	p = clampf(p, 0.0, 1.0)
	match style:
		"orbit":
			if not _draw_frame(ci, r, "approach", p):
				_draw_neon(ci, r, p, hold)
			elif hold:
				ci.draw_rect(r.grow(-r.size.x * 0.08), Color(Neon.MAGENTA, 0.15 * p))
		"pulse":
			_draw_pulse(ci, r, p, hold)
		_:
			_draw_neon(ci, r, p, hold)


static func draw_burst(ci: CanvasItem, r: Rect2, grade: int, age: float, style: String) -> void:
	age = clampf(age, 0.0, 1.0)
	grade = clampi(grade, 0, BURST_SHEETS.size() - 1)
	if style == "orbit" and _draw_frame(ci, r, BURST_SHEETS[grade], age):
		return
	var c := GRADE_COLORS[grade]
	var e := ease(age, 0.4)                           # fast out, slow settle
	var grow := r.grow(r.size.x * 0.10 * e)
	var a := 1.0 - ease(age, 2.0)
	Neon.draw_panel(ci, grow, Color(c, a), Color(c, 0.18 * a), 0.8 * a)


# ---- styles ---------------------------------------------------------------

static func _draw_neon(ci: CanvasItem, r: Rect2, p: float, hold: bool) -> void:
	var k := ease(p, 1.8)                              # gentle start, quicker finish
	var side := r.size.x * (0.22 + 0.70 * k)
	var c := Neon.MAGENTA if hold else Neon.CYAN
	var box := Rect2(r.get_center() - Vector2(side, side) * 0.5, Vector2(side, side))
	Neon.draw_panel(ci, box, Color(c, 0.35 + 0.65 * p), Color(c, 0.10 + 0.25 * p), p, side * 0.16, 3.0)


static func _draw_pulse(ci: CanvasItem, r: Rect2, p: float, hold: bool) -> void:
	var k := ease(p, -1.8)                             # ease in and out
	var ctr := r.get_center()
	var c := Neon.MAGENTA if hold else Neon.YELLOW
	var reach := r.size.x * (0.62 - 0.30 * k)
	var arm := r.size.x * 0.16
	var w := 3.0 + 3.0 * p
	for dir in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var tip: Vector2 = ctr + dir * reach
		var side := Vector2(dir.y, dir.x)
		var pts := PackedVector2Array([tip - side * arm - dir * arm, tip, tip + side * arm - dir * arm])
		ci.draw_polyline(pts, Color(c, 0.25 * p), w + 6.0, true)
		ci.draw_polyline(pts, Color(c, 0.4 + 0.6 * p), w, true)
	ci.draw_circle(ctr, r.size.x * 0.05 * (0.4 + p), Color(c, 0.3 + 0.7 * p))
	var ring := r.size.x * 0.34 * (1.2 - 0.2 * k)
	ci.draw_arc(ctr, ring, 0.0, TAU, 48, Color(Neon.CYAN, 0.12 + 0.35 * p), 2.0, true)


# ---- sprite sheets --------------------------------------------------------

static func _draw_frame(ci: CanvasItem, r: Rect2, sheet: String, t: float) -> bool:
	var s = _sheet(sheet)
	if s == null:
		return false
	var count: int = s.count
	var f := clampi(int(t * (count - 1) + 0.5), 0, count - 1)
	var size: float = s.size
	var src := Rect2((f % s.columns) * size, (f / s.columns) * size, size, size)
	ci.draw_texture_rect_region(s.tex, r, src)
	return true


static func _sheet(name: String) -> Variant:
	if _sheets.has(name):
		return _sheets[name]
	var info := {}
	var meta = JSON.parse_string(FileAccess.get_file_as_string(ORBIT_DIR + "marker.json"))
	if typeof(meta) == TYPE_DICTIONARY and meta.has(name):
		var tex: Texture2D = load(ORBIT_DIR + str(meta[name].sprite_sheet))
		if tex != null:
			info = {"tex": tex, "count": int(meta[name].count), "columns": int(meta[name].columns),
				"size": float(meta.get("size", 192))}
	_sheets[name] = info if not info.is_empty() else null
	return _sheets[name]
