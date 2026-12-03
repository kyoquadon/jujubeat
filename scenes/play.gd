class_name PlayScene
extends Control
## Minimal play loop: loads a memon chart, plays its audio (or a generated
## click track), shows placeholder markers, judges presses from PanelInput
## (touch and remappable keys) and shows a result screen.

const START_MENU := "res://scenes/start_menu.tscn"
const PLAY_SCENE := "res://scenes/play.tscn"
## ASSUMPTION (docs/spec.md section 7): 3 to 4 s count-in before the chart.
const LEAD_IN := 3.0
## ASSUMPTION (docs/spec.md section 2): 600 ms default marker lead.
const MARKER_LEAD := 0.6
## Seconds after the last note before the result screen appears.
const RESULT_DELAY := 1.0
## Seconds of click track after the last note.
const TAIL_AUDIO := 2.0

@export var chart_path := "res://charts/first_steps.memon"
## Empty picks the first difficulty in the file.
@export var difficulty := ""
@export var autoplay := false
## When false, the saved offset is not read (tests set user_offset_ms directly).
@export var use_saved_settings := true
## Where results are saved. Tests point this at a scratch file.
var scores_path := HighScores.DEFAULT_PATH

var user_offset_ms := 0.0
## Tests set a FakeClock here before adding the scene to the tree.
var clock_override: Object = null

var song: Song
var chart: Chart
var judge: Judge
var score: Score
var conductor: Conductor
var load_error := ""

var _clock: Object
var _bot: Autoplay
var _judge_tween: Tween
var _combo_tween: Tween
var _count_tween: Tween
var _last_count_text := ""
## Result of the last finished play: true if it set a new best.
var new_record := false
var _finished := false
var _last_judgement_time := -INF

@onready var header: Control = %Header
@onready var board: BoardView = %Board
@onready var input: PanelInput = %PanelInput
@onready var music: AudioStreamPlayer = %Music
@onready var title_label: Label = %Title
@onready var score_label: Label = %ScoreLabel
@onready var judge_label: Label = %JudgeLabel
@onready var combo_label: Label = %ComboLabel
@onready var results: Control = %Results
@onready var countdown: Label = %Countdown


## Replaces the current scene with a new play scene.
static func open(tree: SceneTree, path: String, diff: String, p_autoplay: bool) -> void:
	var play: Control = load(PLAY_SCENE).instantiate()
	play.chart_path = path
	play.difficulty = diff
	play.autoplay = p_autoplay
	var old := tree.current_scene
	tree.root.add_child(play)
	tree.current_scene = play
	if old != null:
		old.queue_free()


func _ready() -> void:
	_apply_style()
	%QuitButton.pressed.connect(_to_menu)
	%ResultMenuButton.pressed.connect(_to_menu)
	%RetryButton.pressed.connect(func(): open(get_tree(), chart_path, difficulty, autoplay))
	resized.connect(_layout)
	header.resized.connect(_layout)
	_layout()

	var marker_lead := MARKER_LEAD
	var marker_style := "orbit"
	if use_saved_settings:
		var settings := GameSettings.new()
		settings.load_from()
		user_offset_ms = settings.offset_ms
		marker_lead = settings.marker_lead_ms / 1000.0
		marker_style = settings.marker_style

	var loader := MemonLoader.new()
	song = loader.load_path(chart_path)
	if song == null:
		_show_error(loader.error)
		return
	if difficulty == "" or not song.charts.has(difficulty):
		difficulty = song.difficulty_names()[0]
	chart = song.charts[difficulty]
	title_label.text = "%s   %s %s%s" % [song.title, difficulty, chart.level, "   AUTO" if autoplay else ""]

	judge = Judge.new(chart)
	score = Score.new(chart.note_count())
	judge.note_judged.connect(_on_note_judged)
	judge.hold_started.connect(_on_hold_started)
	if autoplay:
		_bot = Autoplay.new(chart)

	board.judge = judge
	board.lead = marker_lead
	board.style = marker_style
	board.gap = input.gap
	board.key_labels.clear()
	for i in PanelGrid.COUNT:
		board.key_labels.append(input.key_map.short_label_for(i))

	music.stream = _load_audio()
	if clock_override != null:
		_clock = clock_override
	else:
		var audio_clock := AudioClock.new(music, LEAD_IN)
		audio_clock.start()
		_clock = audio_clock
	conductor = Conductor.new(_clock)
	conductor.user_offset_ms = user_offset_ms
	input.panel_pressed.connect(_on_panel_pressed)
	input.panel_released.connect(_on_panel_released)
	_refresh_labels()


func _load_audio() -> AudioStream:
	var path := song.audio_path
	if path != "":
		if ResourceLoader.exists(path):
			var res = load(path)
			if res is AudioStream:
				return res
		elif FileAccess.file_exists(path):
			# Private songs in import/ are not imported by the editor.
			match path.get_extension().to_lower():
				"ogg":
					return AudioStreamOggVorbis.load_from_file(path)
				"mp3":
					return AudioStreamMP3.load_from_file(path)
				"wav":
					return AudioStreamWAV.load_from_file(path)
		push_warning("Could not load audio %s, using a click track" % path)
	return Metronome.build(chart.timing, chart.last_time() + TAIL_AUDIO)


func _process(_delta: float) -> void:
	tick(Time.get_ticks_usec())


## Advances the game to the clock's current time. `now_usec` pairs the frame
## with the system timer so input timestamps map onto the song.
func tick(now_usec: int) -> void:
	if judge == null:
		return
	if _clock is AudioClock:
		_clock.update(now_usec)
	var t := conductor.sample(now_usec)
	if _bot != null:
		for e in _bot.poll(t):
			judge.update(e.time)
			if e.down:
				judge.press(e.panel, e.time)
			else:
				judge.release(e.panel, e.time)
			board.set_held(e.panel, e.down)
	judge.update(t)
	board.show_time(t)
	_update_countdown(_clock.now())
	if t - _last_judgement_time > 0.6:
		judge_label.text = " "
	if not _finished and judge.is_finished() and t >= chart.last_time() + RESULT_DELAY:
		_show_results()


## Big "3, 2, 1, GO!" over the board during the lead-in, on the clock's own
## time (negative until the song starts at 0). Empty once the song is going.
static func countdown_text(clock_time: float) -> String:
	if clock_time < -2.0:
		return "3"
	if clock_time < -1.0:
		return "2"
	if clock_time < 0.0:
		return "1"
	if clock_time < 0.6:
		return "GO!"
	return ""


func _update_countdown(clock_time: float) -> void:
	var text := countdown_text(clock_time)
	countdown.text = text
	if text != _last_count_text:
		_last_count_text = text
		if text != "":
			# Each number lands with a soft overshoot (ease-out-back).
			countdown.pivot_offset = countdown.size * 0.5
			countdown.scale = Vector2(1.5, 1.5)
			if _count_tween:
				_count_tween.kill()
			_count_tween = create_tween()
			_count_tween.tween_property(countdown, "scale", Vector2.ONE, 0.35) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if text == "":
		return
	# Each number starts bright and fades over its second.
	var into := clock_time - floorf(clock_time)
	if text == "GO!":
		into = clock_time / 0.6
	countdown.modulate = Color(1, 1, 1, clampf(1.0 - into * 0.7, 0.0, 1.0))
	if text == "3" and clock_time < -3.0:
		countdown.modulate.a = 1.0


func _on_panel_pressed(index: int, time_usec: int) -> void:
	board.set_held(index, true)
	if judge == null or _bot != null or _finished:
		return
	var t := conductor.time_at_usec(time_usec)
	judge.update(t)
	judge.press(index, t)


func _on_panel_released(index: int, time_usec: int) -> void:
	board.set_held(index, false)
	if judge == null or _bot != null or _finished:
		return
	var t := conductor.time_at_usec(time_usec)
	judge.update(t)
	judge.release(index, t)


func _on_note_judged(note: ChartNote, grade: int, error: float) -> void:
	score.add(grade, error)
	board.flash(note.panel, grade)
	_show_judgement(grade, error)
	_refresh_labels()


func _on_hold_started(note: ChartNote, grade: int, error: float) -> void:
	board.flash(note.panel, grade)
	_show_judgement(grade, error)


func _show_judgement(grade: int, error: float) -> void:
	var text := Grade.name_of(grade)
	# Cosmetic FAST / SLOW label (spec section 3), not shown for PERFECT or MISS.
	if grade != Grade.PERFECT and grade != Grade.MISS and error != 0.0:
		text += " FAST" if error < 0.0 else " SLOW"
	judge_label.text = text
	judge_label.modulate = BoardView.GRADE_COLORS[grade].lightened(0.2)
	_last_judgement_time = conductor.song_time()
	# Pop in: start large, settle with an ease-out-back.
	judge_label.pivot_offset = judge_label.size * 0.5
	judge_label.scale = Vector2(1.35, 1.35)
	if _judge_tween:
		_judge_tween.kill()
	_judge_tween = create_tween()
	_judge_tween.tween_property(judge_label, "scale", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _refresh_labels() -> void:
	score_label.text = format_points(score.total())
	var had_combo := combo_label.text
	combo_label.text = "%d COMBO" % score.combo if score.combo >= 2 else " "
	if combo_label.text != had_combo and score.combo >= 2:
		combo_label.pivot_offset = combo_label.size * 0.5
		combo_label.scale = Vector2(1.15, 1.15)
		if _combo_tween:
			_combo_tween.kill()
		_combo_tween = create_tween()
		_combo_tween.tween_property(combo_label, "scale", Vector2.ONE, 0.16) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _show_results() -> void:
	_finished = true
	input.release_all()
	%RankLabel.text = score.rank()
	%LampLabel.text = score.lamp()
	var lines := PackedStringArray([
		format_points(score.total()),
		"Notes %s + Bonus %s" % [format_points(score.note_score()), format_points(score.bonus())],
		"Max combo %d / %d" % [score.max_combo, chart.note_count()],
		"PERFECT %d   GREAT %d   GOOD %d" % [score.count(Grade.PERFECT), score.count(Grade.GREAT), score.count(Grade.GOOD)],
		"POOR %d   MISS %d" % [score.count(Grade.POOR), score.count(Grade.MISS)],
		"FAST %d   SLOW %d" % [score.early, score.late],
	])
	var best_line := ""
	if not autoplay:
		# Autoplay runs are not records.
		var scores := HighScores.new()
		scores.load_from(scores_path)
		var before := scores.best(chart_path, difficulty)
		new_record = scores.submit(chart_path, difficulty, score.total(), score.rank(), score.lamp())
		if new_record:
			best_line = "NEW RECORD" + ("" if before.is_empty() else "   (was %s)" % format_points(int(before.score)))
		else:
			best_line = "Best %s %s" % [before.rank, format_points(int(before.score))]
	%ResultText.text = "\n".join(lines)
	%BestLabel.text = best_line
	%BestLabel.visible = best_line != ""
	%BestLabel.add_theme_color_override("font_color", Neon.YELLOW if new_record else Neon.DIM)
	_show_results_panel()


func _show_error(message: String) -> void:
	load_error = message
	title_label.text = chart_path.get_file()
	%RankLabel.text = "Cannot load chart"
	%RankLabel.add_theme_font_size_override("font_size", 40)
	%LampLabel.text = ""
	%ResultText.text = message
	%RetryButton.visible = false
	_show_results_panel()


## Fades the dim in and eases the results panel up from slightly smaller.
func _show_results_panel() -> void:
	results.visible = true
	results.modulate.a = 0.0
	var panel: Control = %ResultPanel
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.9, 0.9)
	var t := create_tween().set_parallel(true)
	t.tween_property(results, "modulate:a", 1.0, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(panel, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var rank: Label = %RankLabel
	rank.pivot_offset = rank.size * 0.5
	rank.scale = Vector2(1.6, 1.6)
	t.tween_property(rank, "scale", Vector2.ONE, 0.5).set_delay(0.15) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Neon look: animated backdrop, display fonts, a framed results panel.
func _apply_style() -> void:
	var old_bg := get_node_or_null("Background")
	if old_bg:
		old_bg.visible = false
	var bg := NeonBackground.new()
	add_child(bg)
	move_child(bg, 0)
	score_label.add_theme_font_override("font", Neon.display_font())
	score_label.add_theme_color_override("font_color", Neon.CYAN)
	combo_label.add_theme_font_override("font", Neon.display_font())
	combo_label.add_theme_color_override("font_color", Neon.MAGENTA)
	judge_label.add_theme_font_override("font", Neon.display_font())
	countdown.add_theme_font_override("font", Neon.display_font())
	countdown.add_theme_color_override("font_color", Neon.YELLOW)
	countdown.add_theme_color_override("font_outline_color", Color(Neon.MAGENTA, 0.8))
	title_label.add_theme_font_override("font", Neon.bold_font())
	var rank: Label = %RankLabel
	rank.add_theme_font_override("font", Neon.display_font())
	rank.add_theme_color_override("font_color", Neon.YELLOW)
	%LampLabel.add_theme_font_override("font", Neon.display_font())
	%LampLabel.add_theme_color_override("font_color", Neon.MAGENTA)
	var dim: ColorRect = results.get_node("Dim")
	dim.color = Color(Neon.BG, 0.82)
	# Frame the results box in a neon panel, and add the best-score line.
	var box: Control = results.get_node("Center/ResultPanel/Box")
	var best := Label.new()
	best.name = "BestLabel"
	best.unique_name_in_owner = true
	best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	best.add_theme_font_override("font", Neon.display_font())
	best.add_theme_font_size_override("font_size", 22)
	box.add_child(best)
	best.owner = self
	box.move_child(best, 2)
	best.visible = false
	var quit: Button = %QuitButton
	quit.text = ""
	quit.icon = load("res://assets/icons/ui/back.svg")
	quit.expand_icon = true
	quit.custom_minimum_size = Vector2(56, 48)
	quit.tooltip_text = "Back to song select"


func _to_menu() -> void:
	get_tree().change_scene_to_file(START_MENU)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_to_menu()


func _layout() -> void:
	if board == null:
		return
	var top := header.size.y + 32.0
	var side: float = minf(size.x - 32.0, size.y - top - 16.0)
	side = maxf(side, 64.0)
	board.size = Vector2(side, side)
	board.position = Vector2((size.x - side) * 0.5, top + (size.y - top - side) * 0.5)
	if countdown != null:
		countdown.position = board.position
		countdown.size = board.size
		countdown.add_theme_font_size_override("font_size", int(side * 0.38))


## 1234567 -> "1,234,567"
static func format_points(points: int) -> String:
	var s := str(absi(points))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if points < 0 else "") + s + out
