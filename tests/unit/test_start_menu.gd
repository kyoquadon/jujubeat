extends GutTest

var menu: Control


func before_each() -> void:
	menu = load("res://scenes/start_menu.tscn").instantiate()
	add_child_autofree(menu)


func test_is_main_scene() -> void:
	assert_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://scenes/start_menu.tscn")


func test_lists_every_bundled_difficulty() -> void:
	var expected := 0
	for path in menu.chart_files():
		if path.begins_with("res://charts/"):
			expected += MemonLoader.new().load_path(path).charts.size()
	var buttons := 0
	for c in menu.chart_list.get_children():
		if c is Button and not c.disabled:
			buttons += 1
	assert_gte(buttons, expected)
	assert_gte(expected, 4)


func test_touch_test_is_reachable() -> void:
	var b: Button = menu.get_node("%TouchTestButton")
	assert_not_null(b)
	assert_true(ResourceLoader.exists(menu.TOUCH_TEST))
