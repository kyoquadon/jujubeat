extends GutTest
## Numbers checked here come from docs/spec.md section 4.


func _all(grade: int, n: int) -> Score:
	var s := Score.new(n)
	for i in n:
		s.add(grade)
	return s


func test_all_perfect_is_one_million() -> void:
	for n in [1, 7, 100, 500, 1024, 1500]:
		var s := _all(Grade.PERFECT, n)
		assert_eq(s.note_score(), 900000, "n=%d" % n)
		assert_eq(s.bonus(), 100000, "n=%d" % n)
		assert_eq(s.total(), 1000000, "n=%d" % n)
		assert_eq(s.rank(), "EXC")
		assert_true(s.is_excellent())
		assert_eq(s.lamp(), "EXCELLENT")


func test_all_good_with_500_notes_is_about_460k() -> void:
	var s := _all(Grade.GOOD, 500)
	assert_eq(s.note_score(), 360000)
	# floor(1024 / 500) = 2 per note, 1000 total, floor(1000 * 100000 / 1024).
	assert_eq(s.bonus(), 97656)
	assert_eq(s.total(), 457656)
	assert_almost_eq(float(s.total()), 460000.0, 5000.0)
	assert_false(s.is_clear())
	assert_eq(s.rank(), "E")
	assert_eq(s.lamp(), "FAILED")


func test_all_great() -> void:
	var s := _all(Grade.GREAT, 500)
	assert_eq(s.note_score(), 630000)
	assert_eq(s.bonus(), 100000)
	assert_eq(s.total(), 730000)
	assert_eq(s.rank(), "C")
	assert_true(s.is_clear())
	assert_true(s.is_full_combo())
	assert_eq(s.lamp(), "FULL COMBO")


func test_note_score_double_floor() -> void:
	# 3 notes: 2 PERFECT + 1 GREAT -> weighted 2.7; 2.7 * 1e6 / 3 = 900000, * 0.9 = 810000.
	var s := Score.new(3)
	s.add(Grade.PERFECT)
	s.add(Grade.PERFECT)
	s.add(Grade.GREAT)
	assert_eq(s.note_score(), 810000)
	# 7 notes, one PERFECT: floor(1e6 / 7) = 142857, floor(142857 * 0.9) = 128571.
	var t := Score.new(7)
	t.add(Grade.PERFECT)
	assert_eq(t.note_score(), 128571)


func test_shutter_meter_steps_and_clamp() -> void:
	var s := Score.new(100)   # PERFECT +20, GOOD +10, POOR/MISS -81
	s.add(Grade.PERFECT)
	assert_eq(s.shutter, 20)
	s.add(Grade.GOOD)
	assert_eq(s.shutter, 30)
	s.add(Grade.MISS)
	assert_eq(s.shutter, 0, "never below zero")
	for i in 60:
		s.add(Grade.GREAT)
	assert_eq(s.shutter, 1024, "never above 1024")
	s.add(Grade.POOR)
	assert_eq(s.shutter, 1024 - 81)
	assert_eq(s.bonus(), (1024 - 81) * 100000 / 1024)


func test_shutter_denominator_capped_at_1024() -> void:
	var s := Score.new(5000)
	s.add(Grade.PERFECT)
	assert_eq(s.shutter, 2)
	s.add(Grade.MISS)
	assert_eq(s.shutter, 0)


func test_rank_boundaries() -> void:
	var cases := [[999999, "SSS"], [980000, "SSS"], [979999, "SS"], [950000, "SS"], [900000, "S"],
		[850000, "A"], [800000, "B"], [700000, "C"], [699999, "D"], [500000, "D"], [499999, "E"], [0, "E"]]
	for c in cases:
		assert_eq(Score.rank_for(c[0]), c[1], str(c[0]))


func test_combo_rules() -> void:
	var s := Score.new(10)
	s.add(Grade.PERFECT)
	s.add(Grade.GOOD)
	assert_eq(s.combo, 2, "GOOD keeps combo (ASSUMPTION)")
	s.add(Grade.POOR)
	assert_eq(s.combo, 0)
	s.add(Grade.GREAT)
	s.add(Grade.MISS)
	assert_eq(s.combo, 0)
	assert_eq(s.max_combo, 2)
	assert_false(s.is_full_combo())


func test_early_late_counts() -> void:
	var s := Score.new(5)
	s.add(Grade.PERFECT, -0.03)
	s.add(Grade.GREAT, -0.07)
	s.add(Grade.GOOD, 0.12)
	s.add(Grade.MISS, 0.0)
	assert_eq(s.early, 1)
	assert_eq(s.late, 1)


func test_counts_and_judged() -> void:
	var s := Score.new(4)
	s.add(Grade.PERFECT)
	s.add(Grade.POOR)
	assert_eq(s.count(Grade.PERFECT), 1)
	assert_eq(s.count(Grade.POOR), 1)
	assert_eq(s.judged(), 2)


func test_full_combo_needs_every_note() -> void:
	var s := Score.new(3)
	s.add(Grade.PERFECT)
	assert_false(s.is_full_combo(), "song not finished")
