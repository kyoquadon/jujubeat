class_name PanelInput
extends Node
## Turns raw touch and keyboard events into panel presses and releases.
## Every input device (touchscreen, keyboard, future USB controller) ends up
## as `panel_pressed(index, time_usec)` so gameplay code has one source.

signal panel_pressed(index: int, time_usec: int)
signal panel_released(index: int, time_usec: int)

## The on-screen board, used to map touch positions to panels.
@export var board: Control
@export var gap: float = 8.0

var keys: Array[int] = PanelGrid.DEFAULT_KEYS.duplicate()
var _touch_panel := {}            # finger index -> panel index
var _held := PackedInt32Array()   # per-panel hold count


func _ready() -> void:
	_held.resize(PanelGrid.COUNT)


func is_held(index: int) -> bool:
	return index >= 0 and index < PanelGrid.COUNT and _held[index] > 0


func _input(event: InputEvent) -> void:
	var now := Time.get_ticks_usec()
	if event is InputEventScreenTouch:
		_on_touch(event.index, event.position, event.pressed, now)
	elif event is InputEventScreenDrag:
		_on_drag(event.index, event.position, now)
	elif event is InputEventKey and not event.echo:
		var panel := PanelGrid.panel_for_key(event.physical_keycode, keys)
		if panel == -1:
			panel = PanelGrid.panel_for_key(event.keycode, keys)
		if panel != -1:
			_set_panel(panel, event.pressed, now)


func _board_panel(global_pos: Vector2) -> int:
	if board == null:
		return -1
	var local := board.get_global_transform_with_canvas().affine_inverse() * global_pos
	return PanelGrid.panel_at(local, board.size.x, gap)


func _on_touch(finger: int, pos: Vector2, pressed: bool, now: int) -> void:
	if pressed:
		var panel := _board_panel(pos)
		if panel != -1:
			_touch_panel[finger] = panel
			_set_panel(panel, true, now)
	elif _touch_panel.has(finger):
		_set_panel(_touch_panel[finger], false, now)
		_touch_panel.erase(finger)


## ASSUMPTION (check against docs/spec.md): a finger sliding onto another
## panel does not trigger it, since physical buttons need a fresh press.
## Sliding off a panel releases it.
func _on_drag(finger: int, pos: Vector2, now: int) -> void:
	if not _touch_panel.has(finger):
		return
	var panel := _board_panel(pos)
	if panel != _touch_panel[finger]:
		_set_panel(_touch_panel[finger], false, now)
		_touch_panel.erase(finger)


func _set_panel(panel: int, down: bool, now: int) -> void:
	if down:
		_held[panel] += 1
		if _held[panel] == 1:
			panel_pressed.emit(panel, now)
	elif _held[panel] > 0:
		_held[panel] -= 1
		if _held[panel] == 0:
			panel_released.emit(panel, now)
