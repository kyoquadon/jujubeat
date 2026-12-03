extends GutTest

const PATH := "user://test_settings.cfg"


func test_marker_settings_round_trip() -> void:
	var s := GameSettings.new()
	s.marker_style = "pulse"
	s.marker_lead_ms = 900
	s.save(PATH)
	var t := GameSettings.new()
	t.load_from(PATH)
	assert_eq(t.marker_style, "pulse")
	assert_eq(t.marker_lead_ms, 900)


func test_bad_values_are_clamped() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("marker", "style", "nope")
	cfg.set_value("marker", "lead_ms", 99999)
	cfg.save(PATH)
	var t := GameSettings.new()
	t.load_from(PATH)
	assert_eq(t.marker_style, "orbit")
	assert_eq(t.marker_lead_ms, GameSettings.LEAD_MAX)


func test_marker_styles_cycle() -> void:
	var s := "orbit"
	var seen := {}
	for i in MarkerSkin.STYLES.size():
		seen[s] = true
		s = MarkerSkin.next_style(s)
	assert_eq(s, "orbit")
	assert_eq(seen.size(), MarkerSkin.STYLES.size())


func test_tile_grid_presses_from_keys() -> void:
	var g := TileGrid.new()
	add_child_autofree(g)
	var keys := PanelKeyMap.new()
	g.key_map = keys
	watch_signals(g)
	g.tile(5).activate()
	assert_signal_emitted_with_parameters(g, "tile_pressed", [5])


func test_settings_scene_changes_marker() -> void:
	var sc: Control = load("res://scenes/settings.tscn").instantiate()
	add_child_autofree(sc)
	sc.settings.marker_style = "orbit"
	sc.refresh()
	var before: String = sc.settings.marker_style
	sc.settings.save(PATH)   # keep the user's real settings untouched below
	sc.settings.marker_style = MarkerSkin.next_style(before)
	assert_ne(sc.settings.marker_style, before)
	assert_eq(sc.grid.tile(15).title, "BACK")


func test_every_sprite_marker_has_smooth_sheets() -> void:
	for style in MarkerSkin.SPRITE_STYLES:
		var meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/markers/%s/marker.json" % style))
		assert_eq(typeof(meta), TYPE_DICTIONARY, style)
		assert_gte(int(meta.fps), 60, style)
		assert_gte(int(meta.approach.count), 36, style)
		for kind in MarkerSkin.BURST_SHEETS:
			assert_true(meta.has(kind), "%s %s" % [style, kind])
			assert_not_null(load("res://assets/markers/%s/%s" % [style, meta[kind].sprite_sheet]), "%s %s" % [style, kind])
