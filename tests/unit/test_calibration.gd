extends GutTest

const Cal := preload("res://scenes/calibration.gd")


func test_beat_error_wraps_to_nearest_click() -> void:
	assert_almost_eq(Cal.beat_error(2.03, 0.5), 0.03, 0.0001)
	assert_almost_eq(Cal.beat_error(1.98, 0.5), -0.02, 0.0001)
	assert_almost_eq(Cal.beat_error(0.26, 0.5), -0.24, 0.0001)


func test_median_needs_enough_taps() -> void:
	var few: Array[float] = [0.01, 0.02]
	assert_true(is_nan(Cal.median_error(few)))
	var taps: Array[float] = []
	for i in 10:
		taps.append(0.030 + (0.004 if i % 2 else -0.004))
	taps.append(0.5)   # one wild tap does not move the median much
	assert_almost_eq(Cal.median_error(taps), 0.034, 0.0001)


func test_scene_opens_and_apply_needs_taps() -> void:
	var sc: Control = load("res://scenes/calibration.tscn").instantiate()
	add_child_autofree(sc)
	sc.settings.offset_ms = 0
	assert_true(sc.apply_button.disabled)
	for i in 12:
		sc.errors.append(0.040)
	sc._refresh()
	assert_false(sc.apply_button.disabled)
	assert_string_contains(sc.suggest.text, "+40")


func test_settings_has_calibrate_tile() -> void:
	var s: Control = load("res://scenes/settings.tscn").instantiate()
	add_child_autofree(s)
	assert_eq(s.grid.tile(7).title, "CALIBRATE")
	assert_true(ResourceLoader.exists(s.CALIBRATION))
