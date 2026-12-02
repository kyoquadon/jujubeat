extends GutTest


func test_before_start_sits_at_minus_lead_in() -> void:
	var c := AudioClock.new(null, 3.0)
	assert_almost_eq(c.now_at(123), -3.0, 0.000001)


func test_lead_in_runs_on_system_timer() -> void:
	var c := AudioClock.new(null, 2.0)
	c.start(1_000_000)
	assert_almost_eq(c.now_at(1_500_000), -1.5, 0.000001)
	assert_almost_eq(c.now_at(2_000_000), -1.0, 0.000001)


func test_without_audio_time_keeps_running_after_lead_in() -> void:
	var c := AudioClock.new(null, 1.0)
	c.start(0)
	c.update(1_000_000)
	assert_almost_eq(c.now_at(3_000_000), 2.0, 0.000001)


func test_never_runs_backwards() -> void:
	var c := AudioClock.new(null, 2.0)
	c.start(1_000_000)
	var a := c.now_at(1_800_000)
	var b := c.now_at(1_700_000)
	assert_eq(b, a)
