extends GutTest

const CHART := "res://charts/first_steps.memon"

var clock: FakeClock


func _play(autoplay: bool, path := CHART, diff := "BSC") -> PlayScene:
	clock = FakeClock.new()
	var play: PlayScene = load("res://scenes/play.tscn").instantiate()
	play.chart_path = path
	play.difficulty = diff
	play.autoplay = autoplay
	play.use_saved_settings = false
	play.clock_override = clock
	play.set_process(false)   # the test drives time
	add_child_autofree(play)
	return play


func _run_until(play: PlayScene, end: float) -> void:
	while clock.time < end:
		clock.advance(1.0 / 60.0)
		play.tick(int(clock.time * 1_000_000.0))


func test_autoplay_reaches_result_screen_with_full_score() -> void:
	var play := _play(true)
	clock.time = -1.0
	_run_until(play, play.chart.last_time() + PlayScene.RESULT_DELAY + 0.1)
	assert_true(play.results.visible)
	assert_eq(play.score.total(), 1000000)
	assert_eq(play.get_node("%RankLabel").text, "EXC")
	assert_eq(play.get_node("%LampLabel").text, "EXCELLENT")
	assert_string_contains(play.get_node("%ResultText").text, "1,000,000")


func test_tap_on_time_is_perfect_and_scores() -> void:
	var play := _play(false)
	var first: ChartNote = play.chart.notes[0]
	clock.time = first.time
	play.tick(1_000_000)
	play._on_panel_pressed(first.panel, 1_000_000)
	assert_eq(play.judge_label.text, "PERFECT")
	assert_gt(play.score.total(), 0)


func test_late_tap_shows_slow() -> void:
	var play := _play(false)
	var first: ChartNote = play.chart.notes[0]
	clock.time = first.time
	play.tick(1_000_000)
	play._on_panel_pressed(first.panel, 1_120_000)   # 120 ms late
	assert_eq(play.judge_label.text, "GOOD SLOW")


func test_no_input_fails_with_all_misses() -> void:
	var play := _play(false)
	clock.time = -1.0
	_run_until(play, play.chart.last_time() + PlayScene.RESULT_DELAY + 0.1)
	assert_true(play.results.visible)
	assert_eq(play.score.count(Grade.MISS), play.chart.note_count())
	assert_eq(play.get_node("%LampLabel").text, "FAILED")


func test_bad_chart_path_shows_error() -> void:
	var play := _play(false, "res://charts/missing.memon")
	assert_true(play.results.visible)
	assert_string_contains(play.load_error, "could not open")


func test_points_format() -> void:
	assert_eq(PlayScene.format_points(0), "0")
	assert_eq(PlayScene.format_points(999), "999")
	assert_eq(PlayScene.format_points(457656), "457,656")
	assert_eq(PlayScene.format_points(1000000), "1,000,000")


func test_countdown_text() -> void:
	assert_eq(PlayScene.countdown_text(-3.0), "3")
	assert_eq(PlayScene.countdown_text(-2.5), "3")
	assert_eq(PlayScene.countdown_text(-1.5), "2")
	assert_eq(PlayScene.countdown_text(-0.2), "1")
	assert_eq(PlayScene.countdown_text(0.1), "GO!")
	assert_eq(PlayScene.countdown_text(1.0), "")


func test_countdown_shows_during_lead_in_then_clears() -> void:
	var clock := FakeClock.new()
	var play: PlayScene = load("res://scenes/play.tscn").instantiate()
	play.chart_path = "res://charts/first_steps.memon"
	play.use_saved_settings = false
	play.clock_override = clock
	play.set_process(false)
	add_child_autofree(play)
	clock.time = -2.7
	play.tick(0)
	assert_eq(play.countdown.text, "3")
	clock.time = -0.4
	play.tick(0)
	assert_eq(play.countdown.text, "1")
	clock.time = 2.0
	play.tick(0)
	assert_eq(play.countdown.text, "")
