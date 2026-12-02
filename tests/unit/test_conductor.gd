extends GutTest


func test_follows_clock() -> void:
	var clock := FakeClock.new()
	var c := Conductor.new(clock)
	clock.time = 1.5
	assert_almost_eq(c.song_time(), 1.5, 0.000001)
	clock.advance(0.25)
	assert_almost_eq(c.song_time(), 1.75, 0.000001)


func test_positive_user_offset_makes_song_time_later() -> void:
	# Positive offset: sound reaches the player late, so judge later.
	var clock := FakeClock.new()
	var c := Conductor.new(clock)
	c.user_offset_ms = 40.0
	clock.time = 2.0
	assert_almost_eq(c.song_time(), 1.96, 0.000001)


func test_input_timestamps_map_to_song_time() -> void:
	var clock := FakeClock.new()
	var c := Conductor.new(clock)
	clock.time = 10.0
	c.sample(5_000_000)
	# A press 12 ms after the frame sample happened 12 ms later in the song.
	assert_almost_eq(c.time_at_usec(5_012_000), 10.012, 0.000001)
	assert_almost_eq(c.time_at_usec(4_990_000), 9.99, 0.000001)


func test_offset_applies_to_input_mapping() -> void:
	var clock := FakeClock.new()
	var c := Conductor.new(clock)
	c.user_offset_ms = -20.0
	clock.time = 1.0
	c.sample(0)
	assert_almost_eq(c.time_at_usec(0), 1.02, 0.000001)
