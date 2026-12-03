class_name ChartDraft
extends RefCounted
## An editable chart for the chart recorder. Notes live in beats so changing
## the BPM or offset keeps them on the beat. Each note is a Dictionary:
##   {id: int, panel: 0..15, beat: float, length: float (beats, 0 = tap),
##    tail: memon `p` 0..5 for holds, -1 for taps}
## Notes stay sorted by beat, then panel. Ids are stable across edits, so a
## selection survives moves and undo.

const RESOLUTION := 240        # ticks per beat written to memon (S13 default)
const EPS := 0.5 / RESOLUTION  # beats closer than half a tick count as equal
const UNDO_LIMIT := 200

var title := ""
var artist := ""
var audio_file := ""           ## memon metadata.audio, relative to the chart file
var difficulty := "EXT"
var level := 1
var offset := 0.0              ## seconds into the audio where beat 0 falls
var bpm_events: Array = [[0.0, 120.0]]
var notes: Array[Dictionary] = []
## Other difficulties from an opened file, kept as raw memon so saving
## writes them back untouched. Name -> Dictionary.
var other_charts := {}

var _next_id := 1
var _undo: Array = []
var _redo: Array = []
var _gesture_depth := 0


# ---- Timing ----------------------------------------------------------------

func timing() -> ChartTiming:
	return ChartTiming.new(offset, bpm_events)


func bpm() -> float:
	return float(bpm_events[0][1])


## Sets the starting tempo. Later tempo changes (from an opened file) stay.
func set_bpm(value: float) -> void:
	if value > 0.0:
		bpm_events[0] = [float(bpm_events[0][0]), value]


static func snap_beat(beat: float, division: int) -> float:
	if division <= 0:
		return beat
	return roundf(beat * division) / division


## memon `p` for the tail cell next to the note: the right neighbour in its
## row, or the left one on the last column.
static func default_tail(panel: int) -> int:
	var col := PanelGrid.col_of(panel)
	var target := col + 1 if col < PanelGrid.SIZE - 1 else col - 1
	var others: Array[int] = []
	for k in PanelGrid.SIZE:
		if k != col:
			others.append(k)
	return others.find(target)


# ---- Queries ---------------------------------------------------------------

func find(id: int) -> Variant:
	for n in notes:
		if n.id == id:
			return n
	return null


func all_ids() -> Array:
	return notes.map(func(n): return n.id)


## Ids of notes whose head lies in [beat_a, beat_b] on panels panel_a..panel_b.
func ids_in_rect(beat_a: float, beat_b: float, panel_a: int, panel_b: int) -> Array:
	var b0 := minf(beat_a, beat_b) - EPS
	var b1 := maxf(beat_a, beat_b) + EPS
	var p0 := mini(panel_a, panel_b)
	var p1 := maxi(panel_a, panel_b)
	var out := []
	for n in notes:
		if n.beat >= b0 and n.beat <= b1 and n.panel >= p0 and n.panel <= p1:
			out.append(n.id)
	return out


func last_beat() -> float:
	var b := 0.0
	for n in notes:
		b = maxf(b, n.beat + n.length)
	return b


# ---- Edits -----------------------------------------------------------------

## Adds a note and returns its id, or -1 if the panel or beat is invalid.
## Any note on the same panel that it would overlap is replaced.
func add_note(panel: int, beat: float, length: float = 0.0, tail: int = -1) -> int:
	if panel < 0 or panel >= PanelGrid.COUNT or beat < -EPS:
		return -1
	_checkpoint()
	beat = maxf(beat, 0.0)
	var n := {"id": _next_id, "panel": panel, "beat": beat, "length": 0.0, "tail": -1}
	if length > EPS:
		n.length = length
		n.tail = tail if tail >= 0 and tail <= 5 else default_tail(panel)
	_next_id += 1
	var keep: Array[Dictionary] = []
	for other in notes:
		if not _collide(n, other):
			keep.append(other)
	keep.append(n)
	notes = keep
	_sort()
	return n.id


func remove_ids(ids: Array) -> void:
	if ids.is_empty():
		return
	_checkpoint()
	notes = notes.filter(func(n): return not ids.has(n.id))


## Moves the notes by `d_beat` beats and `d_panel` panels (in 0..15 order).
## Returns false and changes nothing if any note would leave the grid, go
## before beat 0, or overlap a note that is not being moved.
func move_ids(ids: Array, d_beat: float, d_panel: int) -> bool:
	if ids.is_empty() or (absf(d_beat) < EPS and d_panel == 0):
		return ids.is_empty() == false
	var moved: Array[Dictionary] = []
	for n in notes:
		if ids.has(n.id):
			var m: Dictionary = n.duplicate()
			m.beat = n.beat + d_beat
			m.panel = n.panel + d_panel
			if m.panel < 0 or m.panel >= PanelGrid.COUNT or m.beat < -EPS:
				return false
			m.beat = maxf(m.beat, 0.0)
			moved.append(m)
	if not _fits(moved, ids):
		return false
	_checkpoint()
	_replace(moved)
	return true


## Sets hold length in beats (0 turns holds back into taps).
## Returns false and changes nothing if a hold would run into the next note.
func set_length(ids: Array, length: float) -> bool:
	var changed: Array[Dictionary] = []
	for n in notes:
		if ids.has(n.id):
			var m: Dictionary = n.duplicate()
			if length > EPS:
				m.length = length
				if m.tail < 0:
					m.tail = default_tail(m.panel)
			else:
				m.length = 0.0
				m.tail = -1
			changed.append(m)
	if changed.is_empty() or not _fits(changed, ids):
		return false
	_checkpoint()
	_replace(changed)
	return true


## Changes hold length by `delta` beats; taps become holds when lengthened.
func change_length(ids: Array, delta: float) -> bool:
	var ok := true
	begin_gesture()
	for id in ids:
		var n = find(id)
		if n != null:
			ok = set_length([id], maxf(n.length + delta, 0.0)) and ok
	end_gesture()
	return ok


## Steps the tail cell of each selected hold to the next of its six options.
func cycle_tail(ids: Array) -> void:
	var any := false
	for n in notes:
		if ids.has(n.id) and n.length > EPS:
			if not any:
				_checkpoint()
				any = true
			n.tail = (n.tail + 1) % 6


## Snaps note heads (and hold lengths) to the grid. Empty `ids` means all notes.
## Notes that would land on top of another note on the same panel are dropped.
func quantize(ids: Array, division: int) -> void:
	if division <= 0 or notes.is_empty():
		return
	_checkpoint()
	var keep: Array[Dictionary] = []
	for n in notes:
		if ids.is_empty() or ids.has(n.id):
			n.beat = snap_beat(n.beat, division)
			if n.length > EPS:
				n.length = maxf(snap_beat(n.length, division), 1.0 / division)
		var clash := false
		for k in keep:
			if _collide(n, k):
				clash = true
				break
		if not clash:
			keep.append(n)
	notes = keep
	_sort()


# ---- Undo ------------------------------------------------------------------

## Groups the edits until end_gesture() into one undo step (for drags).
func begin_gesture() -> void:
	if _gesture_depth == 0:
		_checkpoint()
	_gesture_depth += 1


func end_gesture() -> void:
	_gesture_depth = maxi(_gesture_depth - 1, 0)


func undo() -> bool:
	if _undo.is_empty():
		return false
	_redo.append(_snapshot())
	notes = _undo.pop_back()
	return true


func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append(_snapshot())
	notes = _redo.pop_back()
	return true


func _checkpoint() -> void:
	if _gesture_depth > 0:
		return
	_undo.append(_snapshot())
	if _undo.size() > UNDO_LIMIT:
		_undo.pop_front()
	_redo.clear()


func _snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for n in notes:
		out.append(n.duplicate())
	return out


# ---- memon -----------------------------------------------------------------

func to_memon() -> Dictionary:
	var chart_notes := []
	for n in notes:
		var o := {"n": n.panel, "t": _ticks(n.beat)}
		if n.length > EPS:
			o["l"] = maxi(_ticks(n.length), 1)
			o["p"] = n.tail
		chart_notes.append(o)
	var bpms := []
	for e in bpm_events:
		bpms.append({"beat": _ticks(e[0]), "bpm": e[1]})
	var metadata := {"title": title, "artist": artist}
	if audio_file != "":
		metadata["audio"] = audio_file
	var data := other_charts.duplicate(true)
	data[difficulty] = {"level": level, "notes": chart_notes}
	return {
		"version": "1.0.0",
		"metadata": metadata,
		"timing": {"offset": offset, "resolution": RESOLUTION, "bpms": bpms},
		"data": data,
	}


func to_memon_text() -> String:
	return JSON.stringify(to_memon(), "\t", false) + "\n"


## Opens one difficulty of a memon file for editing. Uses `preferred` if the
## file has it, otherwise the first difficulty. Returns null if the file does
## not load; MemonLoader's message is then in `last_error`.
static var last_error := ""

static func from_memon_text(text: String, preferred: String, source_path: String = "") -> ChartDraft:
	last_error = ""
	var loader := MemonLoader.new()
	var song := loader.parse(text, source_path)
	if song == null:
		last_error = loader.error
		return null
	var names := song.difficulty_names()
	if names.is_empty():
		last_error = "the file has no charts"
		return null
	var diff := preferred if song.charts.has(preferred) else names[0]
	var chart: Chart = song.charts[diff]
	var raw: Dictionary = JSON.parse_string(text)

	var d := ChartDraft.new()
	d.difficulty = diff
	var meta: Dictionary = raw.get("metadata", {})
	d.title = str(meta.get("title", ""))
	d.artist = str(meta.get("artist", ""))
	d.audio_file = str(meta.get("audio", ""))
	var lvl = raw.data[diff].get("level", 1)
	d.level = int(float(lvl)) if str(lvl).is_valid_float() else 1
	d.offset = chart.timing.offset
	d.bpm_events = chart.timing.bpm_events()
	for n in chart.notes:
		var note := {"id": d._next_id, "panel": n.panel, "beat": n.beat,
			"length": n.length, "tail": n.tail_pos if n.is_hold() else -1}
		d._next_id += 1
		d.notes.append(note)
	d._sort()
	# Keep the other difficulties exactly as written. Ones that relied on the
	# file-level timing get a copy of it, so editing this chart's BPM or
	# offset cannot shift them.
	for other in raw.data.keys():
		if other == diff:
			continue
		var c: Dictionary = raw.data[other].duplicate(true)
		if not c.has("timing") and raw.has("timing"):
			c["timing"] = raw.timing.duplicate(true)
		d.other_charts[other] = c
	return d


# ---- Internals -------------------------------------------------------------

static func _ticks(beat: float) -> int:
	return int(roundf(beat * RESOLUTION))


func _sort() -> void:
	notes.sort_custom(func(a, b):
		if absf(a.beat - b.beat) > EPS:
			return a.beat < b.beat
		return a.panel < b.panel)


## True if two notes on the same panel overlap (same head, or one starts
## inside the other's hold). A note may start exactly where a hold ends.
func _collide(a: Dictionary, b: Dictionary) -> bool:
	if a.panel != b.panel or a.id == b.id:
		return false
	if absf(a.beat - b.beat) < EPS:
		return true
	var first := a if a.beat < b.beat else b
	var second := b if first == a else a
	return second.beat < first.beat + first.length - EPS


## Checks the changed notes against each other and against unchanged notes.
func _fits(changed: Array[Dictionary], ids: Array) -> bool:
	for i in changed.size():
		for k in range(i + 1, changed.size()):
			if _collide(changed[i], changed[k]):
				return false
		for n in notes:
			if not ids.has(n.id) and _collide(changed[i], n):
				return false
	return true


func _replace(changed: Array[Dictionary]) -> void:
	var by_id := {}
	for c in changed:
		by_id[c.id] = c
	for i in notes.size():
		if by_id.has(notes[i].id):
			notes[i] = by_id[notes[i].id]
	_sort()
