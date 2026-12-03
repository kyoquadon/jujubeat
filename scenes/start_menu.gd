extends Control
## Song select, laid out like the cabinet: everything is a panel on the 4x4
## grid, so it works with touch, mouse and the 16 panel keys alike.
##
## SONGS page (follows jubeat's song select):
##    0  1  2  3      songs (tap to select; tap the selected song to START)
##    4  5  6  7
##    8  9 10 11      11 songs per page; panel 11 opens OPTIONS
##   12 13 14 15      PREV | NEXT | DIFFICULTY | START
## The difficulty is global, as on the cabinet: DIFFICULTY steps through
## BASIC, ADVANCED, HARD, EXTREME and every song shows its level for it.
##
## OPTIONS page: settings, chart recorder, touch test & keys, songs folder,
## autoplay, QUIT (tap twice) and BACK.

const TOUCH_TEST := "res://scenes/touch_test.tscn"
const RECORDER := "res://scenes/recorder/recorder.tscn"
const SETTINGS := "res://scenes/settings.tscn"
const ICONS := "res://assets/icons/ui/"
const SONGS_PER_PAGE := 11
const T_OPTIONS := 11
const T_PREV := 12
const T_NEXT := 13
const T_DIFF := 14
const T_START := 15
## Cabinet order and colours: BASIC green, ADVANCED yellow, EXTREME red;
## HARD (this game's extra step) sits between ADVANCED and EXTREME in magenta.
const DIFF_ORDER: Array[String] = ["BSC", "ADV", "HARD", "EXT"]
const DIFF_NAMES := {"BSC": "BASIC", "ADV": "ADVANCED", "HARD": "HARD", "EXT": "EXTREME"}
const DIFF_COLORS := {"BSC": Color("39ff88"), "ADV": Color("ffe14d"), "HARD": Color("ff2bd6"), "EXT": Color("ff3355")}

enum Page { SONGS, OPTIONS }

var settings := GameSettings.new()
var scores := HighScores.new()
## [{path, title, artist, charts: {diff: level}}] in library order.
var entries: Array[Dictionary] = []
var errors: Array[String] = []
var page := Page.SONGS
var song_page := 0
var selected := -1           ## index into entries
var difficulty := "EXT"

var grid: TileGrid
var body: BoxContainer
var logo: Label
var page_label: Label
var info_title: Label
var info_artist: Label
var diff_row: HFlowContainer
var hint: Label
var _quit_armed := 0.0
var _logo_tween: Tween
var _info_tween: Tween


func _ready() -> void:
	settings.load_from()
	scores.load_from()
	difficulty = str(_load_pref("difficulty", "EXT"))
	_build()
	get_tree().on_request_permissions_result.connect(func(_p, _g): _refresh_library())
	_scan()
	show_songs()


## Every .memon file the song library finds (bundled charts first).
static func chart_files() -> PackedStringArray:
	var lib := SongLibrary.new()
	lib.scan()
	return lib.charts


# ---- Data ------------------------------------------------------------------

func _scan() -> void:
	entries.clear()
	errors.clear()
	for path in chart_files():
		var loader := MemonLoader.new()
		var song := loader.load_path(path)
		if song == null:
			errors.append("%s: %s" % [path.get_file(), loader.error])
			continue
		var charts := {}
		for d in song.difficulty_names():
			charts[d] = song.charts[d].level
		entries.append({
			"path": path,
			"title": song.title if song.title != "" else path.get_file().get_basename(),
			"artist": song.artist,
			"charts": charts,
		})
	if selected >= entries.size():
		selected = -1


func _page_count() -> int:
	return maxi(1, ceili(entries.size() / float(SONGS_PER_PAGE)))


func _level_text(level) -> String:
	var f := float(level)
	return str(int(f)) if is_equal_approx(f, roundf(f)) else "%.1f" % f


## Plays the selected song at the current difficulty. Returns false if the
## song has no chart for it.
func start_selected() -> bool:
	if selected < 0 or selected >= entries.size():
		return false
	var e := entries[selected]
	if not e.charts.has(difficulty):
		return false
	PlayScene.open(get_tree(), e.path, difficulty, settings.autoplay)
	return true


func cycle_difficulty() -> void:
	var i := DIFF_ORDER.find(difficulty)
	difficulty = DIFF_ORDER[(i + 1) % DIFF_ORDER.size()]
	_save_pref("difficulty", difficulty)
	_fill_songs(false)
	_refresh_info()


# ---- Pages -----------------------------------------------------------------

func show_songs() -> void:
	page = Page.SONGS
	page_label.text = "SELECT MUSIC"
	_fill_songs(true)
	_refresh_info()


func show_options() -> void:
	page = Page.OPTIONS
	page_label.text = "OPTIONS"
	_quit_armed = 0.0
	grid.clear()
	var access := SongLibrary.needs_storage_permission()
	grid.set_tile(0, "SETTINGS", "Markers and timing", "", _icon("settings"))
	grid.set_tile(1, "CHART RECORDER", "Make charts", "", _icon("recorder"))
	grid.set_tile(2, "TOUCH TEST", "and key mapping", "", _icon("touch"))
	if access:
		grid.set_tile(3, "ALLOW ACCESS", "to your songs folder", "", _icon("access"), Neon.YELLOW)
	elif OS.has_feature("android"):
		grid.set_tile(3, "REFRESH SONGS", "rescan the songs folder", "", _icon("refresh"))
	else:
		grid.set_tile(3, "SONGS FOLDER", "open it", "", _icon("folder"))
	grid.set_tile(4, "AUTOPLAY", "", "ON" if settings.autoplay else "OFF", _icon("autoplay"),
		Neon.GREEN if settings.autoplay else Neon.CYAN).selected = settings.autoplay
	grid.set_tile(12, "QUIT", "", "", _icon("quit"), Neon.RED)
	grid.set_tile(15, "BACK", "", "", _icon("back"), Neon.MAGENTA)
	grid.cascade()
	info_title.text = "Settings, tools and quit"
	info_artist.text = ""
	_clear_diff_row()
	hint.text = _songs_hint()


func _fill_songs(animate: bool) -> void:
	grid.clear()
	var first := song_page * SONGS_PER_PAGE
	for slot in SONGS_PER_PAGE:
		var idx := first + slot
		if idx >= entries.size():
			continue
		var e := entries[idx]
		var has: bool = e.charts.has(difficulty)
		var best := scores.best(e.path, difficulty) if has else {}
		var badge := "%s %s" % [difficulty, _level_text(e.charts[difficulty])] if has else "NO %s" % difficulty
		if not best.is_empty():
			badge += "   " + best.rank
		var t := grid.set_tile(_slot_tile(slot), e.title, e.artist, badge, null,
			DIFF_COLORS.get(difficulty, Neon.CYAN))
		t.selected = idx == selected
		t.disabled = not has
	grid.set_tile(T_OPTIONS, "OPTIONS", "", "", _icon("menu"), Neon.MAGENTA)
	var pages := _page_count()
	grid.set_tile(T_PREV, "", "", "%d / %d" % [song_page + 1, pages], _icon("prev")).disabled = pages <= 1
	grid.set_tile(T_NEXT, "", "", "", _icon("next")).disabled = pages <= 1
	grid.set_tile(T_DIFF, "DIFFICULTY", DIFF_NAMES.get(difficulty, difficulty), "", null,
		DIFF_COLORS.get(difficulty, Neon.CYAN))
	var can_start: bool = selected >= 0 and entries[selected].charts.has(difficulty)
	var start := grid.set_tile(T_START, "START", "", "", _icon("play"), Neon.YELLOW)
	start.disabled = not can_start
	if animate:
		grid.cascade()


func _slot_tile(slot: int) -> int:
	return slot   # slots 0..10 are panels 0..10


# ---- Input -----------------------------------------------------------------

func _on_tile(i: int) -> void:
	if page == Page.OPTIONS:
		_on_option(i)
		return
	match i:
		T_OPTIONS: show_options()
		T_PREV: _turn_page(-1)
		T_NEXT: _turn_page(1)
		T_DIFF: cycle_difficulty()
		T_START: start_selected()
		_:
			var idx := song_page * SONGS_PER_PAGE + i
			if idx >= entries.size():
				return
			if idx == selected:
				start_selected()   # second tap on the selected song starts it
			else:
				selected = idx
				_fill_songs(false)
				_refresh_info()


func _turn_page(dir: int) -> void:
	song_page = posmod(song_page + dir, _page_count())
	_fill_songs(true)


func _on_option(i: int) -> void:
	match i:
		0: get_tree().change_scene_to_file(SETTINGS)
		1: get_tree().change_scene_to_file(RECORDER)
		2: get_tree().change_scene_to_file(TOUCH_TEST)
		3: _on_songs_folder_button()
		4:
			settings.autoplay = not settings.autoplay
			settings.save()
			var t := grid.tile(4)
			t.badge = "ON" if settings.autoplay else "OFF"
			t.accent = Neon.GREEN if settings.autoplay else Neon.CYAN
			t.selected = settings.autoplay
		12:
			var now := Time.get_ticks_msec() / 1000.0
			if now - _quit_armed < 3.0:
				get_tree().quit()
			else:
				_quit_armed = now
				grid.tile(12).subtitle = "TAP AGAIN TO QUIT"
		15: show_songs()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if page == Page.OPTIONS:
			show_songs()
		else:
			get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_RESUMED and is_node_ready():
		# Coming back from Android's settings screen after allowing access.
		_refresh_library()


func _on_songs_folder_button() -> void:
	if SongLibrary.needs_storage_permission():
		OS.request_permissions()   # Android 11+: opens the All files access screen
	elif OS.has_feature("android"):
		_refresh_library()
	else:
		var dir := ProjectSettings.globalize_path(SongLibrary.songs_dir())
		DirAccess.make_dir_recursive_absolute(dir)
		OS.shell_open(dir)


func _refresh_library() -> void:
	DirAccess.make_dir_recursive_absolute(SongLibrary.songs_dir())
	_scan()
	if page == Page.SONGS:
		show_songs()
	else:
		show_options()


# ---- Header ----------------------------------------------------------------

func _refresh_info() -> void:
	if page != Page.SONGS:
		return
	hint.text = _songs_hint()
	_clear_diff_row()
	if selected < 0:
		info_title.text = "Pick a song"
		info_artist.text = "%d songs" % entries.size()
		return
	var e := entries[selected]
	info_title.text = e.title
	info_artist.text = e.artist
	for d in DIFF_ORDER:
		if not e.charts.has(d):
			continue
		var best := scores.best(e.path, d)
		var l := Label.new()
		l.text = "%s %s%s" % [d, _level_text(e.charts[d]), "  " + best.rank if not best.is_empty() else ""]
		l.add_theme_font_override("font", Neon.display_font())
		l.add_theme_font_size_override("font_size", 16)
		var c: Color = DIFF_COLORS[d]
		l.add_theme_color_override("font_color", c if d == difficulty else Color(c, 0.4))
		diff_row.add_child(l)
	var cur := scores.best(e.path, difficulty)
	if not cur.is_empty():
		var b := Label.new()
		b.text = "BEST %s  %s" % [PlayScene.format_points(int(cur.score)), cur.lamp]
		b.add_theme_font_override("font", Neon.display_font())
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_color_override("font_color", Neon.DIM)
		diff_row.add_child(b)
	# Slide the new title in softly.
	info_title.modulate.a = 0.0
	info_title.position.x += 12
	if _info_tween:
		_info_tween.kill()
	_info_tween = create_tween().set_parallel(true)
	_info_tween.tween_property(info_title, "modulate:a", 1.0, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _clear_diff_row() -> void:
	for c in diff_row.get_children():
		c.queue_free()


func _songs_hint() -> String:
	var dir := ProjectSettings.globalize_path(SongLibrary.songs_dir())
	var t := ""
	if SongLibrary.needs_storage_permission():
		t = "Allow access in OPTIONS, then copy songs to " + dir
	elif entries.is_empty():
		t = "No songs yet. Copy songs and charts to " + dir
	else:
		t = "Songs folder: " + dir
	if not errors.is_empty():
		t += "\n%d chart(s) did not load: %s" % [errors.size(), errors[0]]
	return t


# ---- Layout ----------------------------------------------------------------

func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(NeonBackground.new())
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	body = BoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	margin.add_child(body)

	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	body.add_child(header)
	logo = Label.new()
	logo.text = "JUJUBEAT"
	logo.add_theme_font_override("font", Neon.display_font())
	logo.add_theme_font_size_override("font_size", 46)
	logo.add_theme_color_override("font_color", Neon.CYAN)
	logo.add_theme_color_override("font_shadow_color", Color(Neon.MAGENTA, 0.75))
	logo.add_theme_constant_override("shadow_offset_x", 3)
	logo.add_theme_constant_override("shadow_offset_y", 0)
	header.add_child(logo)
	page_label = Label.new()
	page_label.add_theme_font_override("font", Neon.display_font())
	page_label.add_theme_font_size_override("font_size", 16)
	page_label.add_theme_color_override("font_color", Neon.MAGENTA)
	header.add_child(page_label)
	var info := PanelContainer.new()
	header.add_child(info)
	var info_box := VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 4)
	info.add_child(info_box)
	info_title = Label.new()
	info_title.add_theme_font_override("font", Neon.bold_font())
	info_title.add_theme_font_size_override("font_size", 30)
	info_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_title.max_lines_visible = 2
	info_box.add_child(info_title)
	info_artist = Label.new()
	info_artist.add_theme_color_override("font_color", Neon.DIM)
	info_box.add_child(info_artist)
	diff_row = HFlowContainer.new()
	diff_row.add_theme_constant_override("h_separation", 14)
	info_box.add_child(diff_row)
	hint = Label.new()
	hint.add_theme_color_override("font_color", Neon.DIM)
	hint.add_theme_font_size_override("font_size", 15)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(hint)

	grid = TileGrid.new()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.custom_minimum_size = Vector2(280, 280)
	var keys := PanelKeyMap.new()
	keys.load_from()
	grid.key_map = keys
	grid.tile_pressed.connect(_on_tile)
	body.add_child(grid)

	resized.connect(_on_resized)
	_on_resized()
	# Idle: the logo's glow breathes slowly (ease in and out).
	_logo_tween = create_tween().set_loops()
	_logo_tween.tween_property(logo, "modulate", Color(1.25, 1.25, 1.25), 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_logo_tween.tween_property(logo, "modulate", Color(0.85, 0.85, 0.85), 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _on_resized() -> void:
	if body == null:
		return
	var tall := size.y > size.x
	body.vertical = tall
	var header: Control = body.get_child(0)
	header.custom_minimum_size.x = 0.0 if tall else clampf(size.x * 0.32, 240.0, 460.0)
	header.size_flags_horizontal = Control.SIZE_FILL


func _icon(name: String) -> Texture2D:
	return load(ICONS + name + ".svg")


func _load_pref(key: String, default):
	var cfg := ConfigFile.new()
	cfg.load("user://menu.cfg")
	return cfg.get_value("menu", key, default)


func _save_pref(key: String, value) -> void:
	var cfg := ConfigFile.new()
	cfg.load("user://menu.cfg")
	cfg.set_value("menu", key, value)
	cfg.save("user://menu.cfg")
