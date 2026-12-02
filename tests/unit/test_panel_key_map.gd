extends GutTest

const TMP := "user://test_keymap.cfg"

var map: PanelKeyMap


func before_each() -> void:
	map = PanelKeyMap.new()


func after_each() -> void:
	if FileAccess.file_exists(TMP):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))


func test_defaults() -> void:
	assert_eq(map.panel_for(KEY_1), 0)
	assert_eq(map.panel_for(KEY_V), 15)
	assert_eq(map.panel_for(KEY_P), -1)


func test_assign_new_key() -> void:
	map.assign(0, KEY_P)
	assert_eq(map.panel_for(KEY_P), 0)
	assert_eq(map.panel_for(KEY_1), -1)


func test_assign_used_key_swaps() -> void:
	map.assign(0, KEY_V)
	assert_eq(map.key_for(0), KEY_V)
	assert_eq(map.key_for(15), KEY_1)


func test_assign_ignores_bad_input() -> void:
	map.assign(16, KEY_P)
	map.assign(0, KEY_NONE)
	assert_eq(map.key_for(0), KEY_1)


func test_save_and_load_round_trip() -> void:
	map.assign(5, KEY_K)
	assert_eq(map.save(TMP), OK)
	var other := PanelKeyMap.new()
	assert_true(other.load_from(TMP))
	assert_eq(other.key_for(5), KEY_K)
	assert_eq(other.keys, map.keys)


func test_missing_file_keeps_defaults() -> void:
	assert_false(map.load_from("user://does_not_exist.cfg"))
	assert_eq(map.key_for(0), KEY_1)


func test_duplicate_keys_in_file_rejected() -> void:
	var cfg := ConfigFile.new()
	for i in PanelGrid.COUNT:
		cfg.set_value(PanelKeyMap.SECTION, str(i), KEY_A)
	cfg.save(TMP)
	assert_false(map.load_from(TMP))
	assert_eq(map.key_for(0), KEY_1)


func test_reset() -> void:
	map.assign(3, KEY_L)
	map.reset()
	assert_eq(map.keys, PanelGrid.DEFAULT_KEYS)


func test_short_labels_fit() -> void:
	map.assign(0, KEY_BACKSPACE)
	map.assign(1, KEY_KP_7)
	map.assign(2, KEY_KP_DIVIDE)
	map.assign(3, KEY_NUMLOCK)
	assert_eq(map.short_label_for(0), "Bksp")
	assert_eq(map.short_label_for(1), "7")
	assert_eq(map.short_label_for(2), "/")
	assert_eq(map.short_label_for(3), "NumLk")
	for i in PanelGrid.COUNT:
		assert_lte(map.short_label_for(i).length(), 5)
