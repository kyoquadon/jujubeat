extends GutTest


func _sample(wav: AudioStreamWAV, i: int) -> int:
	return wav.data.decode_s16(i * 2)


func test_clicks_on_beats_silence_between() -> void:
	var timing := ChartTiming.new(0.5, [[0.0, 120.0]])
	var wav := Metronome.build(timing, 3.0, 8000)
	assert_eq(wav.format, AudioStreamWAV.FORMAT_16_BITS)
	assert_eq(wav.mix_rate, 8000)
	assert_eq(wav.data.size(), 3 * 8000 * 2)
	# Beat 0 at 0.5 s, beat 1 at 1.0 s, beat -1 at 0.0 s.
	var loud := 0
	for i in range(4000, 4100):
		loud = maxi(loud, absi(_sample(wav, i)))
	assert_gt(loud, 1000, "click at beat 0")
	var quiet := 0
	for i in range(5500, 7500):
		quiet = maxi(quiet, absi(_sample(wav, i)))
	assert_eq(quiet, 0, "silence between beats")


func test_click_times_follow_bpm_changes() -> void:
	var timing := ChartTiming.new(0.0, [[0.0, 120.0], [2.0, 60.0]])
	var times := Metronome.click_times(timing, 4.0)
	# Beats 0..4 at 0, 0.5, 1.0 (tempo halves here), 2.0, 3.0 s.
	assert_eq(times.size(), 5)
	assert_almost_eq(times[1], 0.5, 0.000001)
	assert_almost_eq(times[2], 1.0, 0.000001)
	assert_almost_eq(times[3], 2.0, 0.000001)
	assert_almost_eq(times[4], 3.0, 0.000001)
