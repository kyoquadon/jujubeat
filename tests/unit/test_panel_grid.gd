extends GutTest


func test_index_round_trip() -> void:
	for i in PanelGrid.COUNT:
		assert_eq(PanelGrid.index_of(PanelGrid.row_of(i), PanelGrid.col_of(i)), i)


func test_index_out_of_range() -> void:
	assert_eq(PanelGrid.index_of(-1, 0), -1)
	assert_eq(PanelGrid.index_of(0, 4), -1)


func test_corners_map_to_panels() -> void:
	assert_eq(PanelGrid.panel_at(Vector2(10, 10), 400.0), 0)
	assert_eq(PanelGrid.panel_at(Vector2(390, 10), 400.0), 3)
	assert_eq(PanelGrid.panel_at(Vector2(10, 390), 400.0), 12)
	assert_eq(PanelGrid.panel_at(Vector2(390, 390), 400.0), 15)


func test_outside_board_is_no_panel() -> void:
	assert_eq(PanelGrid.panel_at(Vector2(-1, 10), 400.0), -1)
	assert_eq(PanelGrid.panel_at(Vector2(400, 10), 400.0), -1)


func test_gap_is_dead_zone() -> void:
	# Cell size 100, gap 10: x = 99 sits in the gap between panels 0 and 1.
	assert_eq(PanelGrid.panel_at(Vector2(99, 50), 400.0, 10.0), -1)
	assert_eq(PanelGrid.panel_at(Vector2(50, 50), 400.0, 10.0), 0)


func test_default_keys_cover_all_panels_once() -> void:
	assert_eq(PanelGrid.DEFAULT_KEYS.size(), PanelGrid.COUNT)
	for i in PanelGrid.COUNT:
		assert_eq(PanelGrid.panel_for_key(PanelGrid.DEFAULT_KEYS[i]), i)
	assert_eq(PanelGrid.panel_for_key(KEY_P), -1)
