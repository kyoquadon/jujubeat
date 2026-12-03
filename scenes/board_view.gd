class_name BoardView
extends Control
## The 4x4 play board in the Neon style. Draws each panel as a cut-corner neon
## frame that eases up while pressed, a slow idle glow wave across the board,
## the note markers in the chosen MarkerSkin style, hold trails, and an eased
## grade burst on every judged note.

const KEY_LABEL := Color(0.8, 0.95, 1.0, 0.30)
const HOLD := Neon.MAGENTA
## Kept for callers that colour judgement text by grade.
const GRADE_COLORS: Array[Color] = MarkerSkin.GRADE_COLORS
const BURST_SECONDS := 0.33
## Press highlight eases in over this long and out over twice as long.
const PRESS_SECONDS := 0.06

var judge: Judge
var time := 0.0
## ASSUMPTION (docs/spec.md section 2): 600 ms from marker start to timing
## point by default; the player can change it in Settings.
var lead := 0.6
var gap := 8.0
var key_labels: Array[String] = []
var style := "orbit"

var _held := PackedByteArray()
var _press_v := PackedFloat32Array()
var _flash_grade := PackedInt32Array()
var _flash_time := PackedFloat64Array()
var _cursor := 0
var _last_frame := 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_held.resize(PanelGrid.COUNT)
	_press_v.resize(PanelGrid.COUNT)
	_flash_grade.resize(PanelGrid.COUNT)
	_flash_grade.fill(-1)
	_flash_time.resize(PanelGrid.COUNT)
	_last_frame = Time.get_ticks_msec()
	set_process(true)


func _process(_delta: float) -> void:
	# Ease the press highlights even when the song time is not moving.
	var now := Time.get_ticks_msec()
	var dt := (now - _last_frame) / 1000.0
	_last_frame = now
	for i in PanelGrid.COUNT:
		if _held[i]:
			_press_v[i] = minf(_press_v[i] + dt / PRESS_SECONDS, 1.0)
		else:
			_press_v[i] = maxf(_press_v[i] - dt / (PRESS_SECONDS * 2.0), 0.0)
	queue_redraw()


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
	var font := Neon.bold_font()
	var label_size := int(clampf(size.x / 42.0, 11.0, 20.0))
	var now := Time.get_ticks_msec() / 1000.0
	for i in PanelGrid.COUNT:
		var rect := cell_rect(i)
		var idle := 0.5 + 0.5 * sin(now * 1.2 - (PanelGrid.row_of(i) + PanelGrid.col_of(i)) * 0.55)
		var press := ease(_press_v[i], -2.0)
		var edge := Color(Neon.CYAN, 0.28 + 0.10 * idle + 0.6 * press)
		var fill := Neon.PANEL.lerp(Color(Neon.CYAN, 0.30), press * 0.8)
		Neon.draw_panel(self, rect, edge, fill, 0.15 + 0.1 * idle + 0.7 * press)
		if i < key_labels.size():
			var inset := rect.size.x * 0.09
			draw_string(font, rect.position + Vector2(inset, inset + label_size), key_labels[i],
				HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - inset * 2.0, label_size, KEY_LABEL)
	if judge != null:
		_draw_markers()
	_draw_bursts()


func _draw_markers() -> void:
	var notes := judge.chart.notes
	while _cursor < notes.size() and judge.state[_cursor] == Judge.State.DONE:
		_cursor += 1
	# Collect first, then draw the furthest notes first so the next note to
	# hit on a panel is always drawn on top of any that follow it.
	var shown: Array[int] = []
	for k in range(_cursor, notes.size()):
		var n: ChartNote = notes[k]
		if n.time - time > lead:
			break
		if judge.state[k] != Judge.State.DONE:
			shown.append(k)
	for idx in range(shown.size() - 1, -1, -1):
		var k := shown[idx]
		var n: ChartNote = notes[k]
		var rect := cell_rect(n.panel)
		if judge.state[k] == Judge.State.HOLDING:
			_draw_hold_progress(n, rect)
			continue
		var p := clampf(1.0 - (n.time - time) / lead, 0.0, 1.0)
		if n.is_hold():
			var center := rect.get_center()
			var tail := cell_rect(n.tail_panel()).get_center()
			var w := rect.size.x * 0.09
			draw_line(center, center.lerp(tail, ease(p, -1.6)), Color(HOLD, 0.25 * p), w * 2.2)
			draw_line(center, center.lerp(tail, ease(p, -1.6)), Color(HOLD, 0.5 + 0.5 * p), w)
		MarkerSkin.draw_approach(self, rect, p, style, n.is_hold())


func _draw_hold_progress(n: ChartNote, rect: Rect2) -> void:
	var center := rect.get_center()
	var tail := cell_rect(n.tail_panel()).get_center()
	var remaining := clampf((n.end_time - time) / maxf(n.end_time - n.time, 0.001), 0.0, 1.0)
	var beat := 0.5 + 0.5 * sin(time * TAU * 2.0)
	Neon.draw_panel(self, rect.grow(-rect.size.x * 0.05), HOLD, Color(HOLD, 0.25 + 0.15 * beat), 0.8)
	draw_line(center, center.lerp(tail, remaining), Color(HOLD, 0.35), rect.size.x * 0.2)
	draw_line(center, center.lerp(tail, remaining), HOLD, rect.size.x * 0.09)


func _draw_bursts() -> void:
	for i in PanelGrid.COUNT:
		var g := _flash_grade[i]
		if g < 0:
			continue
		var age := (time - _flash_time[i]) / BURST_SECONDS
		if age < 0.0 or age > 1.0:
			continue
		MarkerSkin.draw_burst(self, cell_rect(i), g, age, style)
