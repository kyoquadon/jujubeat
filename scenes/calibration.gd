extends Control
## Audio offset calibration. A metronome plays on the same audio clock the game
## uses; the player taps any panel on each click. Every tap's error against the
## nearest click is plotted, and the median error (with the current offset
## already applied) gives the suggested new offset. APPLY saves it.

const SETTINGS := "res://scenes/settings.tscn"
const ICONS := "res://assets/icons/ui/"
const BPM := 120.0
const BEATS := 64
const WARMUP_BEATS := 4         ## taps during the first beats are ignored
const KEEP_TAPS := 32           ## the stats use the most recent taps
const MIN_TAPS := 8
const PLOT_RANGE := 0.150       ## seconds either side of the beat on the plot
const LEAD_IN := 1.0

var settings := GameSettings.new()
var errors: Array[float] = []   ## seconds; positive = tapped late
var running := false

var board: BoardView
var input: PanelInput
var music: AudioStreamPlayer
var plot: TapPlot
var status: Label
var stats: Label
var suggest: Label
var start_button: Button
var apply_button: Button
var body: BoxContainer
var _clock: AudioClock
var _conductor: Conductor
var _period := 60.0 / BPM


func _ready() -> void:
	settings.load_from()
	_build()
	_refresh()


## Error of a tap at song time `t` against the nearest click, in seconds.
static func beat_error(t: float, period: float) -> float:
	return t - roundf(t / period) * period


## Median of the most recent taps, or NAN when there are too few.
static func median_error(values: Array[float]) -> float:
	if values.size() < MIN_TAPS:
		return NAN
	var recent := values.slice(maxi(0, values.size() - KEEP_TAPS))
	recent.sort()
	var n := recent.size()
	return recent[n / 2] if n % 2 == 1 else (recent[n / 2 - 1] + recent[n / 2]) * 0.5


static func spread(values: Array[float]) -> float:
	var recent := values.slice(maxi(0, values.size() - KEEP_TAPS))
	if recent.size() < 2:
		return NAN
	var m := median_error(values) if values.size() >= MIN_TAPS else 0.0
	var total := 0.0
	for v in recent:
		total += absf(v - m)
	return total / recent.size()


func start() -> void:
	errors.clear()
	var timing := ChartTiming.new(0.0, [[0.0, BPM]])
	music.stream = Metronome.build(timing, BEATS * _period + 0.5)
	_clock = AudioClock.new(music, LEAD_IN)
	_clock.start()
	_conductor = Conductor.new(_clock)
	_conductor.user_offset_ms = settings.offset_ms
	running = true
	_refresh()


func stop() -> void:
	running = false
	music.stop()
	_refresh()


func apply() -> void:
	var m := median_error(errors)
	if is_nan(m):
		return
	settings.offset_ms = clampi(settings.offset_ms + roundi(m * 1000.0), -300, 300)
	settings.save()
	errors.clear()    # taps so far were measured with the old offset
	if _conductor != null:
		_conductor.user_offset_ms = settings.offset_ms
	_refresh()


func _process(_delta: float) -> void:
	if not running or _clock == null:
		return
	var now := Time.get_ticks_usec()
	_clock.update(now)
	var t := _conductor.sample(now)
	board.show_time(t)
	if t >= BEATS * _period + 0.3:
		stop()
		status.text = "Done. Press START to go again."
		return
	if t < 0.0:
		status.text = "Get ready..."
	elif t < WARMUP_BEATS * _period:
		status.text = "Listen to the clicks..."
	else:
		status.text = "Tap any panel on every click"
	# Pulse a centre panel softly on the beat so the screen feels alive.
	plot.beat_phase = fposmod(t, _period) / _period if t >= 0.0 else 0.0


func _on_pressed(panel: int, usec: int) -> void:
	board.set_held(panel, true)
	if not running or _conductor == null:
		return
	var t := _conductor.time_at_usec(usec)
	if t < WARMUP_BEATS * _period - _period * 0.5:
		return
	var e := beat_error(t, _period)
	errors.append(e)
	board.flash(panel, Judge.grade_for_error(absf(e), Judge.WINDOWS))
	_refresh()


func _on_released(panel: int, _usec: int) -> void:
	board.set_held(panel, false)


func _refresh() -> void:
	plot.errors = errors.slice(maxi(0, errors.size() - KEEP_TAPS))
	plot.queue_redraw()
	start_button.text = "STOP" if running else "START"
	start_button.icon = load(ICONS + ("quit" if running else "play") + ".svg")
	var m := median_error(errors)
	var offset_text := "Current offset: %+d ms" % settings.offset_ms
	if is_nan(m):
		stats.text = "%s\nTaps: %d (need %d)" % [offset_text, errors.size(), MIN_TAPS]
		suggest.text = ""
		apply_button.disabled = true
	else:
		var ms := roundi(m * 1000.0)
		var where := "on time" if absi(ms) <= 3 else ("%d ms late" % ms if ms > 0 else "%d ms early" % -ms)
		stats.text = "%s\nTaps: %d   You hit %s   Spread %d ms" % [offset_text, errors.size(), where,
			roundi(spread(errors) * 1000.0)]
		var new_offset := clampi(settings.offset_ms + ms, -300, 300)
		suggest.text = "Suggested offset: %+d ms" % new_offset
		apply_button.disabled = absi(ms) <= 3
	if not running:
		status.text = "Press START, then tap any panel on every click." if errors.is_empty() else status.text


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		get_tree().change_scene_to_file(SETTINGS)


# ---- Layout ----------------------------------------------------------------

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(NeonBackground.new())
	music = AudioStreamPlayer.new()
	add_child(music)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	body = BoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	margin.add_child(body)

	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	body.add_child(header)
	var title := Label.new()
	title.text = "CALIBRATION"
	title.add_theme_font_override("font", Neon.display_font())
	title.add_theme_font_size_override("font_size", 38)
	title.add_theme_color_override("font_color", Neon.CYAN)
	title.add_theme_color_override("font_shadow_color", Color(Neon.MAGENTA, 0.75))
	title.add_theme_constant_override("shadow_offset_x", 3)
	header.add_child(title)
	status = _label(18, Neon.TEXT)
	header.add_child(status)
	plot = TapPlot.new()
	plot.custom_minimum_size = Vector2(240, 110)
	plot.window = PLOT_RANGE
	header.add_child(plot)
	stats = _label(16, Neon.DIM)
	header.add_child(stats)
	suggest = _label(22, Neon.YELLOW)
	suggest.add_theme_font_override("font", Neon.display_font())
	header.add_child(suggest)
	var buttons := HFlowContainer.new()
	buttons.add_theme_constant_override("h_separation", 10)
	buttons.add_theme_constant_override("v_separation", 10)
	header.add_child(buttons)
	start_button = _button(buttons, "START", "play", func(): stop() if running else start())
	apply_button = _button(buttons, "APPLY", "offset", apply)
	_button(buttons, "CLEAR", "refresh", func():
		errors.clear()
		_refresh())
	_button(buttons, "BACK", "back", func(): get_tree().change_scene_to_file(SETTINGS))
	var note := _label(14, Neon.DIM)
	note.text = "Tap with the sound, not the flash. Use the headphones or speaker you play with: Bluetooth adds delay."
	header.add_child(note)

	var square := AspectRatioContainer.new()
	square.ratio = 1.0
	square.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	square.size_flags_vertical = Control.SIZE_EXPAND_FILL
	square.custom_minimum_size = Vector2(260, 260)
	body.add_child(square)
	board = BoardView.new()
	square.add_child(board)
	input = PanelInput.new()
	input.board = board
	input.use_saved_keys = true
	input.panel_pressed.connect(_on_pressed)
	input.panel_released.connect(_on_released)
	add_child(input)
	board.gap = input.gap
	var keys := PanelKeyMap.new()
	keys.load_from()
	for i in PanelGrid.COUNT:
		board.key_labels.append(keys.short_label_for(i))

	resized.connect(_on_resized)
	_on_resized()


func _on_resized() -> void:
	if body == null:
		return
	var tall := size.y > size.x
	body.vertical = tall
	var header: Control = body.get_child(0)
	header.custom_minimum_size.x = 0.0 if tall else clampf(size.x * 0.36, 280.0, 520.0)


func _label(font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(parent: Control, text: String, icon_name: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = load(ICONS + icon_name + ".svg")
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 22)
	b.custom_minimum_size = Vector2(110, 48)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b
