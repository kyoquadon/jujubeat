extends GutTest
## Regression test from docs/build-plan.md step 2: the bot must score
## 1,000,000 on every bundled chart.

const CHART_DIR := "res://charts"


func _chart_files() -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(CHART_DIR):
		if f.ends_with(".memon"):
			out.append(CHART_DIR.path_join(f))
	return out


func test_there_are_bundled_charts() -> void:
	assert_gte(_chart_files().size(), 2)


func test_every_bundled_chart_loads() -> void:
	for path in _chart_files():
		var loader := MemonLoader.new()
		assert_not_null(loader.load_path(path), "%s: %s" % [path, loader.error])


func test_autoplay_scores_one_million_on_every_chart() -> void:
	var played := 0
	for path in _chart_files():
		var loader := MemonLoader.new()
		var song := loader.load_path(path)
		for diff in song.difficulty_names():
			var chart: Chart = song.charts[diff]
			var score := Autoplay.play(chart)
			assert_eq(score.total(), 1000000, "%s %s" % [path, diff])
			assert_eq(score.judged(), chart.note_count())
			assert_eq(score.lamp(), "EXCELLENT")
			played += 1
	assert_gte(played, 2)


func test_bundled_charts_cover_chords_bpm_change_and_holds() -> void:
	var has_chord := false
	var has_bpm_change := false
	var has_hold := false
	for path in _chart_files():
		var song := MemonLoader.new().load_path(path)
		for diff in song.difficulty_names():
			var chart: Chart = song.charts[diff]
			if chart.timing.bpm_change_count() > 0:
				has_bpm_change = true
			for i in chart.notes.size():
				if chart.notes[i].is_hold():
					has_hold = true
				if i > 0 and is_equal_approx(chart.notes[i].time, chart.notes[i - 1].time):
					has_chord = true
	assert_true(has_chord)
	assert_true(has_bpm_change)
	assert_true(has_hold)


func test_events_release_before_repress() -> void:
	var text := JSON.stringify({"version": "1.0.0", "data": {"EXT": {"notes": [
		{"n": 0, "t": 0, "l": 240, "p": 1}, {"n": 0, "t": 240}]}}})
	var chart: Chart = MemonLoader.new().parse(text).charts["EXT"]
	var events := Autoplay.events_for(chart)
	# press, release at hold end, press again at the same time, release.
	assert_eq(events.size(), 4)
	assert_true(events[0].down)
	assert_false(events[1].down)
	assert_true(events[2].down)
	assert_almost_eq(events[1].time, events[2].time, 0.000001)
	assert_eq(Autoplay.play(chart).total(), 1000000)


func test_poll_returns_due_events_once() -> void:
	var text := JSON.stringify({"version": "1.0.0", "data": {"EXT": {"notes": [
		{"n": 0, "t": 240}, {"n": 1, "t": 480}]}}})
	var bot := Autoplay.new(MemonLoader.new().parse(text).charts["EXT"])
	assert_eq(bot.poll(0.4).size(), 0)
	assert_eq(bot.poll(0.5).size(), 1)
	assert_eq(bot.poll(0.5).size(), 0)
	assert_eq(bot.poll(5.0).size(), 3)
