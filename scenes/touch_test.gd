extends Control
## Step 0 smoke test: lights each panel while held, counts the most panels
## held at once, and lets the player remap the keyboard key for each panel.
## On a tablet: press all 16 panels to confirm full multi-touch.
## On a PC: press the keys shown on the panels, or use "Remap keys".

const IDLE := Color(0.12, 0.13, 0.16)
const LIT := Color(0.98, 0.62, 0.16)
const TARGET := Color(0.20, 0.55, 0.95)
const START_MENU := "res://scenes/start_menu.tscn"

@onready var board: Control = %Board
@onready var header: Control = %Header
@onready var input: PanelInput = %PanelInput
@onready var status: Label = %Status
@onready var remap_button: Button = %RemapButton
@onready var reset_button: Button = %ResetButton

var _cells: Array[ColorRect] = []
var _labels: Array[Label] = []
var _max_held := 0
var _last_press_usec := 0
var _last_gap_ms := 0.0
var _remap_panel := -1   # -1 when not remapping
var _keys_before_remap: Array[int] = []


func _ready() -> void:
	for i in PanelGrid.COUNT:
		var cell := ColorRect.new()
		cell.color = IDLE
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := Label.new()
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 28)
		label.modulate = Color(1, 1, 1, 0.55)
		cell.add_child(label)
		board.add_child(cell)
		_cells.append(cell)
		_labels.append(label)
	board.resized.connect(_layout)
	resized.connect(_layout)
	header.resized.connect(_layout)
	input.panel_pressed.connect(_on_pressed)
	input.panel_released.connect(_on_released)
	remap_button.pressed.connect(_start_remap)
	reset_button.pressed.connect(_reset_keys)
	%BackButton.pressed.connect(_to_menu)
	_layout()
	_refresh_labels()
	_refresh()


func _layout() -> void:
	var top := header.size.y + 24.0
	var side: float = min(size.x - 32.0, size.y - top - 16.0)
	side = max(side, 64.0)
	board.size = Vector2(side, side)
	board.position = Vector2((size.x - side) * 0.5, top + (size.y - top - side) * 0.5)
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


func _to_menu() -> void:
	get_tree().change_scene_to_file(START_MENU)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_to_menu()


# ---- Key remapping -------------------------------------------------------

func _start_remap() -> void:
	input.release_all()
	input.listening = false
	_keys_before_remap = input.key_map.keys.duplicate()
	_remap_panel = 0
	_paint_remap()


func _input(event: InputEvent) -> void:
	if _remap_panel == -1:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	if event.keycode == KEY_ESCAPE:
		input.key_map.keys = _keys_before_remap.duplicate()   # discard changes
		_finish_remap("Remapping cancelled.")
		return
	var key: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	input.key_map.assign(_remap_panel, key)
	_refresh_labels()
	_remap_panel += 1
	if _remap_panel >= PanelGrid.COUNT:
		var saved := input.key_map.save() == OK
		_finish_remap("Keys saved." if saved else "Keys set, but could not be saved.")
	else:
		_paint_remap()


func _paint_remap() -> void:
	for i in PanelGrid.COUNT:
		_cells[i].color = TARGET if i == _remap_panel else IDLE
	status.text = "Press the key for the blue panel (%d of 16). Esc cancels." % (_remap_panel + 1)
	remap_button.disabled = true
	reset_button.disabled = true


func _finish_remap(message: String) -> void:
	_remap_panel = -1
	for c in _cells:
		c.color = IDLE
	input.listening = true
	remap_button.disabled = false
	reset_button.disabled = false
	_refresh_labels()
	status.text = message


func _reset_keys() -> void:
	input.key_map.reset()
	input.key_map.save()
	_refresh_labels()
	status.text = "Keys reset to the default layout."


func _refresh_labels() -> void:
	for i in PanelGrid.COUNT:
		_labels[i].text = input.key_map.short_label_for(i)


# ---- Status --------------------------------------------------------------

func _held_count() -> int:
	var n := 0
	for i in PanelGrid.COUNT:
		if input.is_held(i):
			n += 1
	return n


func _refresh() -> void:
	if _remap_panel != -1:
		return
	status.text = "Held now: %d   Most at once: %d / 16   Gap between last two presses: %.1f ms" % [
		_held_count(), _max_held, _last_gap_ms]
