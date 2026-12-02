extends Control
## Step 0 smoke test for tablets: lights each panel while held, counts the
## most panels held at once, and shows the gap between the last two presses.
## Install the debug APK and press all 16 panels to confirm full multi-touch.

const IDLE := Color(0.12, 0.13, 0.16)
const LIT := Color(0.98, 0.62, 0.16)

@onready var board: Control = %Board
@onready var input: PanelInput = %PanelInput
@onready var status: Label = %Status

var _cells: Array[ColorRect] = []
var _max_held := 0
var _last_press_usec := 0
var _last_gap_ms := 0.0


func _ready() -> void:
	for i in PanelGrid.COUNT:
		var cell := ColorRect.new()
		cell.color = IDLE
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		board.add_child(cell)
		_cells.append(cell)
	board.resized.connect(_layout)
	resized.connect(_layout)
	input.panel_pressed.connect(_on_pressed)
	input.panel_released.connect(_on_released)
	_layout()
	_refresh()


func _layout() -> void:
	var side: float = min(size.x, size.y - 96.0)
	side = max(side, 64.0)
	board.size = Vector2(side, side)
	board.position = Vector2((size.x - side) * 0.5, 96.0 + (size.y - 96.0 - side) * 0.5)
	var cell := side / PanelGrid.SIZE
	var gap := input.gap
	for i in PanelGrid.COUNT:
		var r := PanelGrid.row_of(i)
		var c := PanelGrid.col_of(i)
		_cells[i].position = Vector2(c * cell + gap * 0.5, r * cell + gap * 0.5)
		_cells[i].size = Vector2(cell - gap, cell - gap)


func _on_pressed(index: int, time_usec: int) -> void:
	_cells[index].color = LIT
	if _last_press_usec > 0:
		_last_gap_ms = (time_usec - _last_press_usec) / 1000.0
	_last_press_usec = time_usec
	_max_held = max(_max_held, _held_count())
	_refresh()


func _on_released(index: int, _time_usec: int) -> void:
	_cells[index].color = IDLE
	_refresh()


func _held_count() -> int:
	var n := 0
	for i in PanelGrid.COUNT:
		if input.is_held(i):
			n += 1
	return n


func _refresh() -> void:
	status.text = "Held now: %d   Most at once: %d / 16   Gap between last two presses: %.1f ms" % [
		_held_count(), _max_held, _last_gap_ms]
