class_name RecorderBoard
extends Control
## 4x4 preview for the chart recorder. Shows the notes coming up at the
## playhead (a square that grows over `lead` seconds, as in the play scene),
## lights panels while pressed, and flashes a panel when a note is recorded.
## Touching a panel records on tablets, through PanelInput.

const IDLE := Color(0.12, 0.13, 0.16)
const PRESSED := Color(0.25, 0.27, 0.34)
const MARKER := Color(0.98, 0.62, 0.16)
const HOLD := Color(0.35, 0.80, 1.0)
const FLASH := Color(1, 1, 1)
const KEY_LABEL := Color(1, 1, 1, 0.3)

var draft: ChartDraft
var time := 0.0
## ASSUMPTION (docs/spec.md section 2): 600 ms marker lead, as in play.
var lead := 0.6
var gap := 8.0
var key_labels: Array[String] = []
var held := PackedByteArray()
var _flash_until := PackedFloat64Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	held.resize(PanelGrid.COUNT)
	_flash_until.resize(PanelGrid.COUNT)


func flash(panel: int) -> void:
	if panel >= 0 and panel < PanelGrid.COUNT:
		_flash_until[panel] = Time.get_ticks_msec() / 1000.0 + 0.12


func cell_rect(panel: int) -> Rect2:
	var side := minf(size.x, size.y)
	var cell := side / PanelGrid.SIZE
	var origin := (size - Vector2(side, side)) * 0.5
	return Rect2(origin + Vector2(PanelGrid.col_of(panel), PanelGrid.row_of(panel)) * cell
		+ Vector2(gap, gap) * 0.5, Vector2(cell - gap, cell - gap))


func _draw() -> void:
	var now_s := Time.get_ticks_msec() / 1000.0
	var font := get_theme_default_font()
	for p in PanelGrid.COUNT:
		var r := cell_rect(p)
		draw_rect(r, PRESSED if held[p] else IDLE)
		if now_s < _flash_until[p]:
			draw_rect(r, Color(FLASH, 0.6))
	if draft != null:
		_draw_notes()
	for p in PanelGrid.COUNT:
		if p < key_labels.size():
			draw_string(font, cell_rect(p).position + Vector2(6, 18), key_labels[p],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 14, KEY_LABEL)


func _draw_notes() -> void:
	var timing := draft.timing()
	for n in draft.notes:
		var t := timing.beat_to_seconds(n.beat)
		var t_end := timing.beat_to_seconds(n.beat + n.length)
		if t - lead > time:
			break
		var r := cell_rect(n.panel)
		if time <= t:
			var k := 1.0 - (t - time) / lead
			var s := r.size * (0.25 + 0.75 * k)
			draw_rect(Rect2(r.get_center() - s * 0.5, s), Color(MARKER, 0.35 + 0.65 * k), false, 4.0)
		elif n.length > 0.0 and time <= t_end:
			draw_rect(r.grow(-4), Color(HOLD, 0.5))
			var tail := ChartNote.tail_panel_for(n.panel, n.tail)
			if tail != -1:
				draw_line(cell_rect(tail).get_center(), r.get_center(), HOLD, 4.0)
		elif time - t < 0.1:
			draw_rect(r, Color(MARKER, 0.5))
