extends GutTest

const EPS := 0.000001


func test_default_is_120_bpm_from_offset() -> void:
	var t := ChartTiming.new(0.0, [[0.0, 120.0]])
	assert_almost_eq(t.beat_to_seconds(0.0), 0.0, EPS)
	assert_almost_eq(t.beat_to_seconds(1.0), 0.5, EPS)
	assert_almost_eq(t.beat_to_seconds(8.0), 4.0, EPS)


func test_offset_is_time_of_beat_zero() -> void:
	var t := ChartTiming.new(1.25, [[0.0, 120.0]])
	assert_almost_eq(t.beat_to_seconds(0.0), 1.25, EPS)
	assert_almost_eq(t.beat_to_seconds(2.0), 2.25, EPS)


func test_bpm_change() -> void:
	# 4 beats at 120 (2 s), then 150 BPM (0.4 s per beat).
	var t := ChartTiming.new(0.0, [[0.0, 120.0], [4.0, 150.0]])
	assert_almost_eq(t.beat_to_seconds(4.0), 2.0, EPS)
	assert_almost_eq(t.beat_to_seconds(5.0), 2.4, EPS)
	assert_almost_eq(t.beat_to_seconds(14.0), 6.0, EPS)
	assert_almost_eq(t.bpm_at(3.99), 120.0, EPS)
	assert_almost_eq(t.bpm_at(4.0), 150.0, EPS)


func test_several_changes_given_out_of_order() -> void:
	var t := ChartTiming.new(0.5, [[8.0, 60.0], [0.0, 240.0], [4.0, 120.0]])
	# 4 beats at 240 = 1 s, 4 beats at 120 = 2 s, then 1 s per beat.
	assert_almost_eq(t.beat_to_seconds(4.0), 1.5, EPS)
	assert_almost_eq(t.beat_to_seconds(8.0), 3.5, EPS)
	assert_almost_eq(t.beat_to_seconds(10.0), 5.5, EPS)


func test_seconds_to_beat_inverts() -> void:
	var t := ChartTiming.new(0.3, [[0.0, 97.0], [3.5, 181.0], [11.25, 72.5]])
	for b in [0.0, 1.0, 3.5, 4.0, 11.25, 20.0, 33.3]:
		assert_almost_eq(t.seconds_to_beat(t.beat_to_seconds(b)), b, 0.00001)


func test_negative_beats_use_first_bpm() -> void:
	var t := ChartTiming.new(1.0, [[0.0, 120.0]])
	assert_almost_eq(t.beat_to_seconds(-2.0), 0.0, EPS)
	assert_almost_eq(t.seconds_to_beat(0.0), -2.0, EPS)
