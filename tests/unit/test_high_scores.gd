extends GutTest

const PATH := "user://test_scores.cfg"


func before_each() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func test_first_play_is_a_new_best() -> void:
	var hs := HighScores.new()
	hs.load_from(PATH)
	assert_true(hs.submit("res://charts/a.memon", "EXT", 900000, "S", "CLEAR"))
	assert_eq(int(hs.best("res://charts/a.memon", "EXT").score), 900000)


func test_lower_score_keeps_best_but_counts_play() -> void:
	var hs := HighScores.new()
	hs.load_from(PATH)
	hs.submit("x/a.memon", "ADV", 950000, "SS", "CLEAR")
	assert_false(hs.submit("x/a.memon", "ADV", 800000, "A", "FULL COMBO"))
	var b := hs.best("x/a.memon", "ADV")
	assert_eq(int(b.score), 950000)
	assert_eq(b.lamp, "FULL COMBO")
	assert_eq(int(b.plays), 2)


func test_scores_survive_reload_and_are_per_difficulty() -> void:
	var hs := HighScores.new()
	hs.load_from(PATH)
	hs.submit("x/a.memon", "BSC", 700000, "B", "CLEAR")
	var again := HighScores.new()
	again.load_from(PATH)
	assert_eq(int(again.best("x/a.memon", "BSC").score), 700000)
	assert_true(again.best("x/a.memon", "EXT").is_empty())
