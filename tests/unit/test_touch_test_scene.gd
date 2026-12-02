extends GutTest

const KEYS := [KEY_Y, KEY_U, KEY_I, KEY_O, KEY_H, KEY_J, KEY_K, KEY_L,
	KEY_B, KEY_N, KEY_M, KEY_COMMA, KEY_7, KEY_8, KEY_9, KEY_0]

var scene: Control


func before_each() -> void:
	_clear_saved()
	scene = load("res://scenes/touch_test.tscn").instantiate()
	add_child_autofree(scene)


func after_each() -> void:
	_clear_saved()


func _clear_saved() -> void:
	var p := ProjectSettings.globalize_path(PanelKeyMap.DEFAULT_PATH)
	if FileAccess.file_exists(PanelKeyMap.DEFAULT_PATH):
		DirAccess.remove_absolute(p)


func _key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	return e


func test_panels_show_default_keys() -> void:
	assert_eq(scene._labels[0].text, "1")
	assert_eq(scene._labels[15].text, "V")


func test_full_remap_saves_and_applies() -> void:
	scene._start_remap()
	assert_false(scene.input.listening, "game input paused while remapping")
	for k in KEYS:
		scene._input(_key(k))
	assert_true(scene.input.listening)
	assert_eq(scene.input.key_map.key_for(0), KEY_Y)
	assert_eq(scene.input.key_map.key_for(15), KEY_0)
	var fresh := PanelKeyMap.new()
	assert_true(fresh.load_from(), "map was saved to disk")
	assert_eq(fresh.key_for(4), KEY_H)


func test_escape_cancels_remap() -> void:
	scene._start_remap()
	scene._input(_key(KEY_Y))
	scene._input(_key(KEY_ESCAPE))
	assert_true(scene.input.listening)
	assert_eq(scene.input.key_map.key_for(0), KEY_1, "unsaved change discarded")
