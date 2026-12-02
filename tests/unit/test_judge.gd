extends GutTest
## Windows used here come from Judge.WINDOWS (docs/spec.md section 3, ASSUMPTION).

var judged: Array = []


func _chart(notes: Array) -> Chart:
	# notes: [panel, beat] or [panel, beat, length_beats, tail_pos]; 60 BPM so 1 beat = 1 s.
	var data := []
	for n in notes:
		var d := {"n": n[0], "t": int(n[1] * 240)}
		if n.size() > 2:
			d["l"] = int(n[2] * 240)
			d["p"] = n[3]
		data.append(d)
	var text := JSON.stringify({"version": "1.0.0", "timing": {"bpms": [{"beat": 0, "bpm": 60}]},
		"data": {"EXT": {"notes": data}}})
	var loader := MemonLoader.new()
	var song := loader.parse(text)
	assert_not_null(song, loader.error)
	return song.charts["EXT"]


func _judge(chart: Chart) -> Judge:
	judged.clear()
	var j := Judge.new(chart)
	j.note_judged.connect(func(note, grade, error): judged.append([note.index, grade, error]))
	return j


func test_grade_boundaries() -> void:
	var w := Judge.WINDOWS
	assert_eq(Judge.grade_for_error(0.0, w), Grade.PERFECT)
	assert_eq(Judge.grade_for_error(-w[Grade.PERFECT], w), Grade.PERFECT)
	assert_eq(Judge.grade_for_error(w[Grade.PERFECT] + 0.001, w), Grade.GREAT)
	assert_eq(Judge.grade_for_error(-w[Grade.GREAT], w), Grade.GREAT)
	assert_eq(Judge.grade_for_error(w[Grade.GOOD], w), Grade.GOOD)
	assert_eq(Judge.grade_for_error(-w[Grade.POOR], w), Grade.POOR)
	assert_eq(Judge.grade_for_error(w[Grade.POOR] + 0.001, w), -1)


func test_spec_default_windows() -> void:
	# docs/spec.md section 3 defaults.
	assert_almost_eq(Judge.WINDOWS[Grade.PERFECT], 0.050, 0.0000001)
	assert_almost_eq(Judge.WINDOWS[Grade.GREAT], 0.100, 0.0000001)
	assert_almost_eq(Judge.WINDOWS[Grade.GOOD], 0.150, 0.0000001)
	assert_almost_eq(Judge.WINDOWS[Grade.POOR], 0.200, 0.0000001)


func test_press_on_time_is_perfect() -> void:
	var j := _judge(_chart([[0, 1.0]]))
	assert_eq(j.press(0, 1.01), Grade.PERFECT)
	assert_eq(judged.size(), 1)
	assert_almost_eq(judged[0][2], 0.01, 0.000001)
	assert_true(j.is_finished())


func test_early_and_late_grades() -> void:
	var j := _judge(_chart([[0, 1.0], [1, 1.0], [2, 1.0]]))
	assert_eq(j.press(0, 0.92), Grade.GREAT)
	assert_eq(j.press(1, 1.13), Grade.GOOD)
	assert_eq(j.press(2, 1.18), Grade.POOR)


func test_press_outside_poor_window_does_nothing() -> void:
	var j := _judge(_chart([[0, 1.0]]))
	assert_eq(j.press(0, 0.5), -1)
	assert_eq(judged.size(), 0)
	assert_eq(j.press(3, 1.0), -1, "wrong panel")


func test_one_touch_consumes_one_note_nearest_first() -> void:
	# Two notes 0.25 s apart on one panel: a press at 1.16 is nearer the second.
	var j := _judge(_chart([[0, 1.0], [0, 1.25]]))
	assert_eq(j.press(0, 1.16), Grade.GREAT)
	assert_eq(judged[0][0], 1, "second note judged")
	assert_eq(judged.size(), 1)
	j.update(1.5)
	assert_eq(judged[1], [0, Grade.MISS, 0.0], "first note missed")


func test_chord_needs_each_panel() -> void:
	var j := _judge(_chart([[0, 1.0], [5, 1.0], [10, 1.0]]))
	j.press(0, 1.0)
	j.press(5, 1.0)
	assert_false(j.is_finished())
	j.update(1.3)
	assert_eq(judged.size(), 3)
	assert_eq(judged[2][1], Grade.MISS)
	assert_true(j.is_finished())


func test_miss_only_after_poor_window() -> void:
	var j := _judge(_chart([[0, 1.0]]))
	j.update(1.0 + Judge.WINDOWS[Grade.POOR])
	assert_eq(judged.size(), 0)
	j.update(1.0 + Judge.WINDOWS[Grade.POOR] + 0.001)
	assert_eq(judged.size(), 1)
	assert_eq(judged[0][1], Grade.MISS)
	assert_eq(j.press(0, 1.21), -1, "already missed")


func test_hold_held_to_end_keeps_head_grade() -> void:
	var j := _judge(_chart([[0, 1.0, 2.0, 1]]))
	var started := []
	j.hold_started.connect(func(note, grade, _e): started.append(grade))
	assert_eq(j.press(0, 1.07), Grade.GREAT)
	assert_eq(started, [Grade.GREAT])
	assert_eq(judged.size(), 0, "hold resolves later")
	j.update(2.9)
	assert_eq(judged.size(), 0)
	j.update(3.0)
	assert_eq(judged.size(), 1)
	assert_eq(judged[0][1], Grade.GREAT)


func test_hold_released_near_tail_keeps_grade() -> void:
	var j := _judge(_chart([[0, 1.0, 2.0, 1]]))
	j.press(0, 1.0)
	j.release(0, 3.0 - Judge.WINDOWS[Grade.GOOD])
	assert_eq(judged[0][1], Grade.PERFECT)


func test_hold_released_early_is_poor() -> void:
	var j := _judge(_chart([[0, 1.0, 2.0, 1]]))
	j.press(0, 1.0)
	j.release(0, 2.0)
	assert_eq(judged[0][1], Grade.POOR)


func test_hold_released_before_head_good_window_is_miss() -> void:
	var j := _judge(_chart([[0, 1.0, 2.0, 1]]))
	j.press(0, 0.95)
	j.release(0, 1.1)
	assert_eq(judged[0][1], Grade.MISS)


func test_hold_never_pressed_is_one_miss() -> void:
	var j := _judge(_chart([[0, 1.0, 2.0, 1]]))
	j.update(5.0)
	assert_eq(judged.size(), 1)
	assert_eq(judged[0][1], Grade.MISS)


func test_alternative_windows_table() -> void:
	var j := Judge.new(_chart([[0, 1.0]]), Judge.WINDOWS_JUJUBE)
	assert_eq(j.press(0, 1.3), Grade.POOR, "533 ms POOR window from S17")
