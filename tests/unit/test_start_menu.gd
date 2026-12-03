extends GutTest

var menu: Control


func before_each() -> void:
	menu = load("res://scenes/start_menu.tscn").instantiate()
	add_child_autofree(menu)


func test_is_main_scene() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://scenes/start_menu.tscn")


func test_lists_every_bundled_song() -> void:
	var bundled := 0
	for path in menu.chart_files():
		if path.begins_with("res://charts/"):
			bundled += 1
	assert_gte(bundled, 1)
	assert_gte(menu.entries.size(), bundled)


func test_bottom_row_follows_the_cabinet() -> void:
	assert_eq(menu.grid.tile(menu.T_PREV).badge.contains("/"), true)
	assert_eq(menu.grid.tile(menu.T_DIFF).title, "DIFFICULTY")
	assert_eq(menu.grid.tile(menu.T_START).title, "START")
	assert_eq(menu.grid.tile(menu.T_OPTIONS).title, "OPTIONS")


func test_start_is_disabled_until_a_song_is_selected() -> void:
	menu.selected = -1
	menu.show_songs()
	assert_true(menu.grid.tile(menu.T_START).disabled)
	assert_false(menu.start_selected())


func test_difficulty_cycles_in_cabinet_order() -> void:
	menu.difficulty = "BSC"
	var seen: Array[String] = []
	for i in 4:
		menu.cycle_difficulty()
		seen.append(menu.difficulty)
	assert_eq(seen, ["ADV", "HARD", "EXT", "BSC"] as Array[String])


func test_selecting_a_song_highlights_it() -> void:
	menu.song_page = 0
	menu.show_songs()
	menu._on_tile(0)
	assert_eq(menu.selected, 0)
	assert_true(menu.grid.tile(0).selected)


func test_options_page_has_quit_and_tools() -> void:
	menu.show_options()
	assert_eq(menu.grid.tile(12).title, "QUIT")
	assert_eq(menu.grid.tile(15).title, "BACK")
	assert_true(ResourceLoader.exists(menu.TOUCH_TEST))
	assert_true(ResourceLoader.exists(menu.RECORDER))
	assert_true(ResourceLoader.exists(menu.SETTINGS))
	menu._on_tile(15)
	assert_eq(menu.page, menu.Page.SONGS)
