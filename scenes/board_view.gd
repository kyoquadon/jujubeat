class_name BoardView
extends Control
## Draws the 4x4 board with placeholder square markers (original art, no
## textures). A marker grows from small to full size over `lead` seconds and
## reaches full size at the note's timing point.

const IDLE := Color(0.12, 0.13, 0.16)
const PRESSED := Color(0.22, 0.24, 0.30)
const MARKER := Color(0.98, 0.62, 0.16)
const TARGET := Color(1, 1, 1, 0.18)
const HOLD := Color(0.35, 0.80, 1.0)
const KEY_LABEL := Color(1, 1, 1, 0.28)
## Flash colour per Grade (PERFECT, GREAT, GOOD, POOR, MISS).
const GRADE_COLORS: Array[Color] = [
	Color(1.0, 0.85, 0.25), Color(0.35, 0.90, 0.45), Color(0.35, 0.60, 1.0),
	Color(0.70, 0.40, 0.90), Color(0.55, 0.20, 0.25),
]
const FLASH_SECONDS := 0.25

var judge: Judge
var time := 0.0
## ASSUMPTION (docs/spec.md section 2): 600 ms from marker start to timing point.
var lead := 0.6
var gap := 8.0
var key_labels: Array[String] = []

var _held := PackedByteArray()
var _flash_grade := PackedInt32Array()
var _flash_time := PackedFloat64Array()
var _cursor := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_held.resize(PanelGrid.COUNT)
	_flash_grade.resize(PanelGrid.COUNT)
	_flash_grade.fill(-1)
	_flash_time.resize(PanelGrid.COUNT)


func set_held(panel: int, down: bool) -> void:
	_held[panel] = 1 if down else 0
	queue_redraw()


func flash(panel: int, grade: int) -> void:
	_flash_grade[panel] = grade
	_flash_time[panel] = time


func show_time(t: float) -> void:
	time = t
	queue_redraw()


func cell_rect(panel: int) -> Rect2:
	var cell := size.x / PanelGrid.SIZE
	var r := PanelGrid.row_of(panel)
	var c := PanelGrid.col_of(panel)
	return Rect2(c * cell + gap * 0.5, r * cell + gap * 0.5, cell - gap, cell - gap)


func _draw() -> void:
	if _held.is_empty():
		return
	var font := ThemeDB.fallback_font
	var label_size := int(clampf(size.x / 40.0, 12.0, 22.0))
	for i in PanelGrid.COUNT:
		var rect := cell_rect(i)
		draw_rect(rect, PRESSED if _held[i] else IDLE)
		draw_rect(rect.grow(-rect.size.x * 0.06), TARGET, false, 2.0)
		if i < key_labels.size():
			var inset := rect.size.x * 0.06 + 6.0
			draw_string(font, rect.position + Vector2(inset, inset + label_size), key_labels[i],
				HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, KEY_LABEL)
	if judge != null:
		_draw_markers()
	_draw_flashes()


func _draw_markers() -> void:
	var notes := judge.chart.notes
	while _cursor < notes.size() and judge.state[_cursor] == Judge.State.DONE:
		_cursor += 1
	for k in range(_cursor, notes.size()):
		var n: ChartNote = notes[k]
		if n.time - time > lead:
			break
		var st := judge.state[k]
		if st == Judge.State.DONE:
			continue
		var rect := cell_rect(n.panel)
		var center := rect.get_center()
		if st == Judge.State.HOLDING:
			_draw_hold_progress(n, rect)
			continue
		var p := clampf(1.0 - (n.time - time) / lead, 0.0, 1.0)
		if n.is_hold():
			var tail := cell_rect(n.tail_panel()).get_center()
			draw_line(center, center.lerp(tail, p), Color(HOLD, 0.5 + 0.5 * p), rect.size.x * 0.10)
		var side := rect.size.x * (0.25 + 0.63 * p)
		var color := Color(HOLD if n.is_hold() else MARKER, 0.35 + 0.65 * p)
		draw_rect(Rect2(center - Vector2(side, side) * 0.5, Vector2(side, side)), color)


func _draw_hold_progress(n: ChartNote, rect: Rect2) -> void:
	var center := rect.get_center()
	var tail := cell_rect(n.tail_panel()).get_center()
	var remaining := clampf((n.end_time - time) / maxf(n.end_time - n.time, 0.001), 0.0, 1.0)
	draw_rect(rect.grow(-rect.size.x * 0.06), Color(HOLD, 0.55))
	draw_line(center, center.lerp(tail, remaining), HOLD, rect.size.x * 0.10)


func _draw_flashes() -> void:
	for i in PanelGrid.COUNT:
		var g := _flash_grade[i]
		if g < 0:
			continue
		var age := time - _flash_time[i]
		if age < 0.0 or age > FLASH_SECONDS:
			continue
		var rect := cell_rect(i)
		var a := 1.0 - age / FLASH_SECONDS
		draw_rect(rect, Color(GRADE_COLORS[g], 0.7 * a), false, rect.size.x * 0.08)
