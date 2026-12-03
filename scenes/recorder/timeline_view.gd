class_name ChartTimelineView
extends Control
## Timeline for the chart recorder: 16 lanes (panels 1..16, top to bottom),
## time running left to right, with a ruler on top.
##
## Mouse:
##   click empty space        add a note (snapped)
##   click a note             select it (Shift+click adds or removes it)
##   drag on empty space      box select (Shift keeps the current selection)
##   drag a selected note     move the whole selection, snapped
##   right click a note       delete it (or the whole selection it is part of)
##   click or drag the ruler  move the playhead
##   drag the playhead line   move the playhead (grab it anywhere it is not on a note)
##   wheel                    scroll; Ctrl+wheel zooms

signal changed
signal seek_requested(beat: float)
signal seek_started      ## the player grabbed the playhead or the ruler
signal seek_finished     ## and let go
signal selection_changed

const GUTTER := 84.0
const RULER := 26.0
const NOTE_W := 10.0
const DRAG_THRESHOLD := 4.0
const PLAYHEAD_GRAB := 6.0     ## px either side of the playhead line that grab it
const WAVE_H := 52.0           ## height of the waveform band under the ruler
const WAVE := Color(0.45, 0.75, 1.0, 0.75)
const ONSET := Color(1.0, 0.85, 0.3, 0.9)
const ZOOM_MIN := 30.0
const ZOOM_MAX := 900.0

const BG := Color(0.06, 0.06, 0.08)
const LANE_A := Color(0.10, 0.11, 0.14)
const LANE_B := Color(0.08, 0.085, 0.11)
const BAR_LINE := Color(1, 1, 1, 0.30)
const BEAT_LINE := Color(1, 1, 1, 0.13)
const SNAP_LINE := Color(1, 1, 1, 0.05)
const NOTE := Color(0.98, 0.62, 0.16)
const HOLD := Color(0.35, 0.80, 1.0, 0.55)
const SELECTED := Color(1, 1, 1)
const PLAYHEAD := Color(1.0, 0.3, 0.35)
const MARQUEE := Color(0.4, 0.7, 1.0, 0.18)
const TEXT := Color(1, 1, 1, 0.55)

var draft: ChartDraft
## How each beat is broken down: grid lines per beat (4 = sixteenth notes in 4/4).
var grid_div := 4
## When off, notes go exactly where you click, drag or press.
var snap_enabled := true
## Draws the beat and breakdown lines (bar lines always show).
var show_grid := true
## Divisions per beat that snapping uses right now: grid_div, or 0 when
## snapping is off. Setting it to 0 turns snapping off; above 0 sets the
## breakdown and turns snapping on.
var snap_div: int:
	get:
		return grid_div if snap_enabled else 0
	set(value):
		if value <= 0:
			snap_enabled = false
		else:
			grid_div = value
			snap_enabled = true
var px_per_beat := 120.0
var scroll_beat := -0.5           ## beat at the left edge of the lanes
var playhead_beat := 0.0
var beats_per_bar := 4
var key_labels: Array[String] = []
var selected := {}                ## note id -> true
## Waveform band (from StemSet): loudness 0..255 at wave_rate per second, on
## the audio timeline, plus detected hits in seconds. Empty hides the band.
var wave_env := PackedByteArray()
var wave_rate := 100
var wave_onsets := PackedFloat32Array()
var wave_name := ""
## Length of the loaded audio in seconds (0 = none). Keeps scrolling on the song.
var song_seconds := 0.0

enum Mode { NONE, MOVE, MARQUEE, SEEK, PENDING_ADD }
var _mode := Mode.NONE
var _press_pos := Vector2.ZERO
var _press_beat := 0.0
var _press_lane := 0
var _applied_beat := 0.0
var _applied_lane := 0
var _marquee_keep := {}
var _hover_pos := Vector2(-1, -1)


func _ready() -> void:
	focus_mode = Control.FOCUS_CLICK
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP


# ---- Geometry --------------------------------------------------------------

## Top of the first lane: under the ruler and the waveform band if shown.
func lanes_top() -> float:
	return RULER + (WAVE_H if not wave_env.is_empty() else 0.0)


func lane_height() -> float:
	return maxf((size.y - lanes_top()) / PanelGrid.COUNT, 8.0)


func beat_to_x(beat: float) -> float:
	return GUTTER + (beat - scroll_beat) * px_per_beat


func x_to_beat(x: float) -> float:
	return scroll_beat + (x - GUTTER) / px_per_beat


func lane_to_y(lane: int) -> float:
	return lanes_top() + lane * lane_height()


func y_to_lane(y: float) -> int:
	return clampi(int(floor((y - lanes_top()) / lane_height())), 0, PanelGrid.COUNT - 1)


func snap_to_grid(beat: float) -> float:
	return ChartDraft.snap_beat(beat, snap_div)


func near_playhead(x: float) -> bool:
	return absf(x - beat_to_x(playhead_beat)) <= PLAYHEAD_GRAB and x >= GUTTER


func visible_beats() -> float:
	return (size.x - GUTTER) / px_per_beat


## Note id under a point (head or hold body), or -1.
func note_at(pos: Vector2) -> int:
	if draft == null or pos.y < lanes_top() or pos.x < GUTTER:
		return -1
	var lane := y_to_lane(pos.y)
	var best := -1
	var best_d := INF
	for n in draft.notes:
		if n.panel != lane:
			continue
		var x0 := beat_to_x(n.beat) - NOTE_W * 0.5 - 2.0
		var x1 := maxf(beat_to_x(n.beat + n.length), x0 + NOTE_W + 4.0)
		if pos.x >= x0 and pos.x <= x1:
			var dist := absf(pos.x - beat_to_x(n.beat))
			if dist < best_d:
				best_d = dist
				best = n.id
	return best


## Scrolls so `beat` is in view, keeping it near the left quarter while playing.
func follow(beat: float) -> void:
	var span := visible_beats()
	if beat < scroll_beat + span * 0.1 or beat > scroll_beat + span * 0.75:
		scroll_beat = beat - span * 0.25
		clamp_scroll()
		queue_redraw()


func zoom_by(factor: float, around_x: float) -> void:
	var anchor := x_to_beat(around_x)
	px_per_beat = clampf(px_per_beat * factor, ZOOM_MIN, ZOOM_MAX)
	scroll_beat = anchor - (around_x - GUTTER) / px_per_beat
	clamp_scroll()
	queue_redraw()


## Keeps the view on the song: from just before the audio starts to just
## after it (or the last note) ends, so it never scrolls into empty space.
func clamp_scroll() -> void:
	if draft == null:
		return
	var timing := draft.timing()
	var first := minf(timing.seconds_to_beat(0.0), 0.0) - 1.0
	var end_beat := draft.last_beat() + 4.0
	if song_seconds > 0.0:
		end_beat = maxf(end_beat, timing.seconds_to_beat(song_seconds) + 1.0)
	var last := maxf(end_beat - visible_beats() * 0.5, first)
	scroll_beat = clampf(scroll_beat, first, last)


# ---- Selection -------------------------------------------------------------

func selected_ids() -> Array:
	# Drop ids of notes that no longer exist (deleted or undone).
	var out := []
	for id in selected.keys():
		if draft != null and draft.find(id) != null:
			out.append(id)
	return out


func select_only(ids: Array) -> void:
	selected.clear()
	for id in ids:
		selected[id] = true
	selection_changed.emit()
	queue_redraw()


func toggle_selected(id: int) -> void:
	if selected.has(id):
		selected.erase(id)
	else:
		selected[id] = true
	selection_changed.emit()
	queue_redraw()


func select_all() -> void:
	select_only(draft.all_ids() if draft != null else [])


func clear_selection() -> void:
	select_only([])


# ---- Mouse -----------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if draft == null:
		return
	if event is InputEventMouseButton:
		_on_button(event)
	elif event is InputEventMouseMotion:
		_hover_pos = event.position
		_on_motion(event)
		queue_redraw()


func _on_button(e: InputEventMouseButton) -> void:
	if e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		var dir := -1.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
		if e.ctrl_pressed:
			zoom_by(1.15 if dir < 0 else 1.0 / 1.15, e.position.x)
		else:
			scroll_beat += dir * visible_beats() * 0.1
			clamp_scroll()
			queue_redraw()
		accept_event()
		return

	if e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
		var hit := note_at(e.position)
		if hit != -1:
			var ids := selected_ids() if selected.has(hit) else [hit]
			draft.remove_ids(ids)
			for id in ids:
				selected.erase(id)
			changed.emit()
			selection_changed.emit()
			queue_redraw()
		accept_event()
		return

	if e.button_index != MOUSE_BUTTON_LEFT:
		return
	if e.pressed:
		grab_focus()
		_press_pos = e.position
		_press_beat = x_to_beat(e.position.x)
		_press_lane = y_to_lane(e.position.y)
		var hit := note_at(e.position)
		if e.position.y < lanes_top() or (hit == -1 and near_playhead(e.position.x)):
			_mode = Mode.SEEK
			seek_started.emit()
			seek_requested.emit(maxf(snap_to_grid(_press_beat), 0.0))
			accept_event()
			return
		if hit != -1:
			if e.shift_pressed:
				toggle_selected(hit)
				_mode = Mode.NONE
				return
			if not selected.has(hit):
				select_only([hit])
			_mode = Mode.MOVE
			_applied_beat = 0.0
			_applied_lane = 0
			draft.begin_gesture()
		else:
			_mode = Mode.PENDING_ADD
			_marquee_keep = selected.duplicate() if e.shift_pressed else {}
		accept_event()
	else:
		_finish_press(e)


func _on_motion(e: InputEventMouseMotion) -> void:
	if _mode == Mode.NONE:
		var grab := e.position.y < lanes_top() or (near_playhead(e.position.x) and note_at(e.position) == -1)
		mouse_default_cursor_shape = Control.CURSOR_HSIZE if grab else Control.CURSOR_ARROW
	match _mode:
		Mode.SEEK:
			seek_requested.emit(maxf(snap_to_grid(x_to_beat(e.position.x)), 0.0))
		Mode.PENDING_ADD:
			if e.position.distance_to(_press_pos) > DRAG_THRESHOLD:
				_mode = Mode.MARQUEE
				_update_marquee(e.position)
		Mode.MARQUEE:
			_update_marquee(e.position)
		Mode.MOVE:
			var raw := x_to_beat(e.position.x) - _press_beat
			var d_beat := snap_to_grid(raw) if snap_div > 0 else raw
			var d_lane := y_to_lane(e.position.y) - _press_lane
			if not is_equal_approx(d_beat, _applied_beat) or d_lane != _applied_lane:
				if draft.move_ids(selected_ids(), d_beat - _applied_beat, d_lane - _applied_lane):
					_applied_beat = d_beat
					_applied_lane = d_lane
					changed.emit()


func _finish_press(e: InputEventMouseButton) -> void:
	match _mode:
		Mode.PENDING_ADD:
			if not e.shift_pressed:
				var beat := snap_to_grid(_press_beat)
				if beat >= 0.0:
					var id := draft.add_note(_press_lane, beat)
					if id != -1:
						select_only([id])
						changed.emit()
		Mode.MOVE:
			draft.end_gesture()
		Mode.MARQUEE:
			selection_changed.emit()
		Mode.SEEK:
			seek_finished.emit()
	_mode = Mode.NONE
	queue_redraw()


func _update_marquee(pos: Vector2) -> void:
	var ids := draft.ids_in_rect(_press_beat, x_to_beat(pos.x), _press_lane, y_to_lane(pos.y))
	selected = _marquee_keep.duplicate()
	for id in ids:
		selected[id] = true
	queue_redraw()


# ---- Drawing ---------------------------------------------------------------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	var lh := lane_height()
	var font := get_theme_default_font()
	var fs := int(clampf(lh * 0.55, 9.0, 15.0))

	for lane in PanelGrid.COUNT:
		var y := lane_to_y(lane)
		var row_group := PanelGrid.row_of(lane)
		draw_rect(Rect2(GUTTER, y, size.x - GUTTER, lh), LANE_A if row_group % 2 == 0 else LANE_B)

	# Grid lines
	var first := floorf(scroll_beat)
	var last := scroll_beat + visible_beats() + 1.0
	var step := 1.0 / maxi(grid_div, 1)
	var show_sub := show_grid and grid_div > 1 and step * px_per_beat >= 6.0
	var sub_col := SNAP_LINE if snap_enabled else Color(SNAP_LINE, SNAP_LINE.a * 0.6)
	var b := first
	while b <= last:
		if show_sub:
			for k in range(1, grid_div):
				var xs := beat_to_x(b + k * step)
				# Half-beat lines a little brighter when the breakdown has them.
				var half := grid_div % 2 == 0 and k * 2 == grid_div
				draw_line(Vector2(xs, RULER), Vector2(xs, size.y), Color(sub_col, sub_col.a * 1.8) if half else sub_col)
		var x := beat_to_x(b)
		if x >= GUTTER:
			var is_bar := posmod(int(b), beats_per_bar) == 0
			if is_bar:
				draw_line(Vector2(x, RULER), Vector2(x, size.y), BAR_LINE, 1.0)
			elif show_grid:
				draw_line(Vector2(x, RULER), Vector2(x, size.y), BEAT_LINE, 1.0)
		b += 1.0

	_draw_wave()

	# Notes
	if draft != null:
		for n in draft.notes:
			var x := beat_to_x(n.beat)
			var x_end := beat_to_x(n.beat + n.length)
			if x_end < GUTTER - NOTE_W or x > size.x + NOTE_W:
				continue
			var y := lane_to_y(n.panel)
			var sel := selected.has(n.id)
			if n.length > 0.0:
				draw_rect(Rect2(x, y + lh * 0.3, x_end - x, lh * 0.4), HOLD)
				var tail := ChartNote.tail_panel_for(n.panel, n.tail)
				draw_string(font, Vector2(x_end + 3, y + lh * 0.75), "tail %d" % (tail + 1),
					HORIZONTAL_ALIGNMENT_LEFT, -1, fs - 2, TEXT)
			var r := Rect2(x - NOTE_W * 0.5, y + 2, NOTE_W, lh - 4)
			draw_rect(r, SELECTED if sel else NOTE)
			if sel:
				draw_rect(r.grow(2), SELECTED, false, 2.0)

	# Marquee
	if _mode == Mode.MARQUEE:
		var r := Rect2(_press_pos, _hover_pos - _press_pos).abs()
		draw_rect(r, MARQUEE)
		draw_rect(r, Color(MARQUEE, 0.8), false, 1.0)

	# Gutter and ruler drawn last so notes slide under them
	draw_rect(Rect2(0, 0, GUTTER, size.y), BG)
	draw_rect(Rect2(0, 0, size.x, RULER), Color(0.13, 0.14, 0.18))
	var bar := ceilf(maxf(scroll_beat, 0.0) / beats_per_bar) * beats_per_bar
	while bar <= last:
		var bx := beat_to_x(bar)
		if bx >= GUTTER:
			draw_line(Vector2(bx, RULER - 8), Vector2(bx, RULER), BAR_LINE, 1.0)
			draw_string(font, Vector2(bx + 11, RULER - 8), "Bar %d" % (int(bar) / beats_per_bar + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT)
		bar += beats_per_bar
	draw_string(font, Vector2(6, RULER - 8), "Panel", HORIZONTAL_ALIGNMENT_LEFT, GUTTER - 8, 12, TEXT)
	if not wave_env.is_empty():
		draw_string(font, Vector2(6, RULER + WAVE_H * 0.5 + 4), wave_name.capitalize(),
			HORIZONTAL_ALIGNMENT_LEFT, GUTTER - 8, 12, WAVE)
	for lane in PanelGrid.COUNT:
		var y := lane_to_y(lane)
		var label := str(lane + 1)
		if lane < key_labels.size() and key_labels[lane] != "":
			label += "  %s" % key_labels[lane]
		draw_string(font, Vector2(6, y + lh * 0.5 + fs * 0.35), label,
			HORIZONTAL_ALIGNMENT_LEFT, GUTTER - 8, fs, TEXT)
		if PanelGrid.col_of(lane) == 0 and lane > 0:
			draw_line(Vector2(0, y), Vector2(size.x, y), Color(1, 1, 1, 0.12))

	var px := beat_to_x(playhead_beat)
	if px >= GUTTER:
		draw_line(Vector2(px, 0), Vector2(px, size.y), PLAYHEAD, 3.0 if _mode == Mode.SEEK else 2.0)
		# Handle on the ruler to show the playhead can be dragged.
		var h := RULER - 4.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(px - 8, 2), Vector2(px + 8, 2), Vector2(px + 8, h - 6), Vector2(px, h), Vector2(px - 8, h - 6)]),
			PLAYHEAD)


## Loudness of the chosen track drawn under the ruler, with a tick on every
## detected hit, so beats can be lined up with what is in the audio.
func _draw_wave() -> void:
	if wave_env.is_empty() or draft == null:
		return
	var top := RULER
	var mid := top + WAVE_H * 0.5
	draw_rect(Rect2(GUTTER, top, size.x - GUTTER, WAVE_H), Color(0.05, 0.07, 0.10))
	var timing := draft.timing()
	var x := GUTTER
	while x < size.x:
		var sec := timing.beat_to_seconds(x_to_beat(x))
		var i := int(sec * wave_rate)
		if i >= 0 and i < wave_env.size():
			var h := wave_env[i] / 255.0 * (WAVE_H * 0.5 - 3.0)
			if h >= 0.5:
				draw_line(Vector2(x, mid - h), Vector2(x, mid + h), WAVE, 2.0)
		x += 2.0
	# Beat lines over the band, so hits can be compared with the grid.
	if show_grid:
		var b := floorf(x_to_beat(GUTTER))
		while beat_to_x(b) < size.x:
			var bx := beat_to_x(b)
			if bx >= GUTTER:
				draw_line(Vector2(bx, top), Vector2(bx, top + WAVE_H), Color(1, 1, 1, 0.22))
			b += 1.0
	var t0 := timing.beat_to_seconds(x_to_beat(GUTTER))
	var t1 := timing.beat_to_seconds(x_to_beat(size.x))
	for t in wave_onsets:
		if t < t0 or t > t1:
			continue
		var ox := beat_to_x(timing.seconds_to_beat(t))
		draw_line(Vector2(ox, top + WAVE_H - 9), Vector2(ox, top + WAVE_H), ONSET, 2.0)
	draw_line(Vector2(GUTTER, top + WAVE_H), Vector2(size.x, top + WAVE_H), Color(1, 1, 1, 0.12))
