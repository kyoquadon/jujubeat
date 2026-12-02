extends GutTest

var input: PanelInput


func before_each() -> void:
	input = PanelInput.new()
	add_child_autofree(input)
	watch_signals(input)


func _key(code: int, pressed: bool) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	return e


func test_key_press_emits_panel_pressed() -> void:
	input._input(_key(KEY_1, true))
	assert_signal_emitted(input, "panel_pressed")
	assert_true(input.is_held(0))


func test_key_release_emits_panel_released() -> void:
	input._input(_key(KEY_V, true))
	input._input(_key(KEY_V, false))
	assert_signal_emitted(input, "panel_released")
	assert_false(input.is_held(15))


func test_echo_is_ignored() -> void:
	var e := _key(KEY_Q, true)
	e.echo = true
	input._input(e)
	assert_signal_not_emitted(input, "panel_pressed")


func test_two_sources_on_one_panel_press_once() -> void:
	input._set_panel(5, true, 1)
	input._set_panel(5, true, 2)
	assert_signal_emit_count(input, "panel_pressed", 1)
	input._set_panel(5, false, 3)
	assert_true(input.is_held(5), "still held by the second source")
	input._set_panel(5, false, 4)
	assert_signal_emit_count(input, "panel_released", 1)


func test_all_sixteen_at_once() -> void:
	for i in PanelGrid.COUNT:
		input._input(_key(PanelGrid.DEFAULT_KEYS[i], true))
	assert_signal_emit_count(input, "panel_pressed", 16)
