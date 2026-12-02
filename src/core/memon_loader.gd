class_name MemonLoader
extends RefCounted
## Clean-room reader for memon 1.0.0 chart files (docs/spec.md section 6,
## https://memon-spec.readthedocs.io). Written from the published docs only.
##
##   var loader := MemonLoader.new()
##   var song := loader.load_path("res://charts/first_steps.memon")
##   if song == null: print(loader.error)
##
## On failure the result is null and `error` names the JSON path at fault,
## for example "data.EXT.notes[3].n: panel must be an integer from 0 to 15".

const DEFAULT_RESOLUTION := 240          # S13
const DEFAULT_BPM := 120.0               # S13
const DEFAULT_OFFSET := 0.0              # S13
const SUPPORTED_MAJOR := "1"

var error := ""


func load_path(path: String) -> Song:
	error = ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return _fail("%s: could not open file (%s)" % [path, error_string(FileAccess.get_open_error())])
	return parse(f.get_as_text(), path)


## `source_path` is used to resolve the audio and jacket paths, which memon
## gives relative to the chart file.
func parse(text: String, source_path: String = "") -> Song:
	error = ""
	var json := JSON.new()
	if json.parse(text) != OK:
		return _fail("not valid JSON (line %d: %s)" % [json.get_error_line(), json.get_error_message()])
	var root = json.data
	if typeof(root) != TYPE_DICTIONARY:
		return _fail("top level must be a JSON object")

	if not root.has("version") or typeof(root.version) != TYPE_STRING:
		return _fail("version: missing or not a string")
	if root.version.get_slice(".", 0) != SUPPORTED_MAJOR:
		return _fail("version: unsupported memon version \"%s\", this loader reads 1.x.y" % root.version)

	var song := Song.new()
	song.source_path = source_path
	var base_dir := source_path.get_base_dir()

	var meta = root.get("metadata", {})
	if typeof(meta) != TYPE_DICTIONARY:
		return _fail("metadata: must be an object")
	song.title = _opt_string(meta, "title")
	song.artist = _opt_string(meta, "artist")
	var audio := _opt_string(meta, "audio")
	if audio != "":
		song.audio_path = base_dir.path_join(audio) if base_dir != "" else audio
	var jacket := _opt_string(meta, "jacket")
	if jacket != "":
		song.jacket_path = base_dir.path_join(jacket) if base_dir != "" else jacket

	var song_timing := {}
	if root.has("timing"):
		song_timing = _read_timing(root.timing, "timing")
		if error != "":
			return null

	if not root.has("data") or typeof(root.data) != TYPE_DICTIONARY:
		return _fail("data: missing or not an object")
	if root.data.is_empty():
		return _fail("data: file has no charts")

	for diff in root.data.keys():
		var chart := _read_chart(String(diff), root.data[diff], song_timing)
		if chart == null:
			return null
		song.charts[chart.difficulty] = chart
	return song


func _read_chart(diff: String, d, song_timing: Dictionary) -> Chart:
	var path := "data.%s" % diff
	if typeof(d) != TYPE_DICTIONARY:
		return _fail("%s: chart must be an object" % path)
	var chart := Chart.new()
	chart.difficulty = diff

	if d.has("level"):
		var lv = d.level
		if typeof(lv) == TYPE_STRING and lv.is_valid_float():
			chart.level = lv
		elif typeof(lv) == TYPE_INT or typeof(lv) == TYPE_FLOAT:
			chart.level = str(int(lv)) if float(lv) == floorf(lv) else str(lv)
		else:
			return _fail("%s.level: must be a number" % path)

	var res := DEFAULT_RESOLUTION
	if d.has("resolution"):
		res = _positive_int(d.resolution)
		if res <= 0:
			return _fail("%s.resolution: must be an integer above 0" % path)

	# ASSUMPTION: chart timing overrides song timing key by key (offset,
	# resolution, bpms each fall back separately). The memon docs page we read
	# defers this to a section we could not see.
	var merged := song_timing.duplicate()
	if d.has("timing"):
		var own := _read_timing(d.timing, path + ".timing")
		if error != "":
			return null
		merged.merge(own, true)
	chart.timing = _build_timing(merged)
	if chart.timing == null:
		return null

	if not d.has("notes") or typeof(d.notes) != TYPE_ARRAY:
		return _fail("%s.notes: missing or not an array" % path)
	if d.notes.is_empty():
		return _fail("%s: chart has no notes" % path)

	for i in d.notes.size():
		var note := _read_note(d.notes[i], "%s.notes[%d]" % [path, i], res, chart.timing)
		if note == null:
			return null
		chart.notes.append(note)

	chart.notes.sort_custom(func(a: ChartNote, b: ChartNote):
		return a.beat < b.beat if a.beat != b.beat else a.panel < b.panel)
	for i in chart.notes.size():
		chart.notes[i].index = i
	if not _check_overlaps(chart, path):
		return null
	return chart


func _read_note(v, path: String, res: int, timing: ChartTiming) -> ChartNote:
	if typeof(v) != TYPE_DICTIONARY:
		return _fail("%s: note must be an object" % path)
	var note := ChartNote.new()
	var n = _integer(v.get("n"))
	if n == null or n < 0 or n >= PanelGrid.COUNT:
		return _fail("%s.n: panel must be an integer from 0 to 15, got %s" % [path, str(v.get("n"))])
	note.panel = n
	if not v.has("t"):
		return _fail("%s.t: missing note time" % path)
	note.beat = _symbolic_beats(v.t, res)
	if is_nan(note.beat):
		return _fail("%s.t: must be ticks (integer >= 0) or [a, b, c] with c > 0" % path)
	if v.has("l"):
		note.length = _symbolic_beats(v.l, res)
		if is_nan(note.length) or note.length <= 0.0:
			return _fail("%s.l: hold length must be above zero" % path)
		var p = _integer(v.get("p"))
		if p == null or p < 0 or p > 5:
			return _fail("%s.p: hold tail position must be an integer from 0 to 5" % path)
		note.tail_pos = p
	note.time = timing.beat_to_seconds(note.beat)
	note.end_time = timing.beat_to_seconds(note.beat + note.length)
	return note


## Two notes on one panel may not share a time, and nothing may start on a
## panel while a hold there is still running (it could never be pressed).
func _check_overlaps(chart: Chart, path: String) -> bool:
	var busy_until := {}   # panel -> end beat of the previous note
	for n in chart.notes:
		if busy_until.has(n.panel):
			var prev: Dictionary = busy_until[n.panel]
			if n.beat < prev.end or (n.beat == prev.beat):
				_fail("%s: notes overlap on panel %d at beat %s" % [path, n.panel, str(n.beat)])
				return false
		busy_until[n.panel] = {"beat": n.beat, "end": n.beat + n.length}
	return true


## Validates a timing object; returns only the keys it sets.
func _read_timing(t, path: String) -> Dictionary:
	if typeof(t) != TYPE_DICTIONARY:
		_fail("%s: must be an object" % path)
		return {}
	var out := {}
	if t.has("offset"):
		var o := _number(t.offset)
		if is_nan(o):
			_fail("%s.offset: must be a number of seconds" % path)
			return {}
		out.offset = o
	if t.has("resolution"):
		var r := _positive_int(t.resolution)
		if r <= 0:
			_fail("%s.resolution: must be an integer above 0" % path)
			return {}
		out.resolution = r
	if t.has("bpms"):
		if typeof(t.bpms) != TYPE_ARRAY or t.bpms.is_empty():
			_fail("%s.bpms: must be a non-empty array" % path)
			return {}
		for i in t.bpms.size():
			var e = t.bpms[i]
			var ep := "%s.bpms[%d]" % [path, i]
			if typeof(e) != TYPE_DICTIONARY or not e.has("beat"):
				_fail("%s: needs \"beat\" and \"bpm\"" % ep)
				return {}
			if is_nan(_symbolic_beats(e.beat, 1)):
				_fail("%s.beat: must be ticks (integer >= 0) or [a, b, c] with c > 0" % ep)
				return {}
			var bpm := _number(e.get("bpm"))
			if is_nan(bpm) or bpm <= 0.0:
				_fail("%s.bpm: must be a number above 0" % ep)
				return {}
		out.bpms = t.bpms
		out.bpms_path = path + ".bpms"
	return out


func _build_timing(merged: Dictionary) -> ChartTiming:
	var res: int = merged.get("resolution", DEFAULT_RESOLUTION)
	var events := []
	if merged.has("bpms"):
		var seen := {}
		for e in merged.bpms:
			var b := _symbolic_beats(e.beat, res)
			if seen.has(b):
				return _fail("%s: two tempo changes at the same beat %s" % [merged.bpms_path, str(b)])
			seen[b] = true
			events.append([b, _number(e.bpm)])
	else:
		events.append([0.0, DEFAULT_BPM])
	return ChartTiming.new(merged.get("offset", DEFAULT_OFFSET), events)


# ---- Value helpers ---------------------------------------------------------

## Symbolic time (S13): integer ticks >= 0, or [a, b, c] meaning a + b / c beats.
## Returns beats, or NAN if invalid.
func _symbolic_beats(v, res: int) -> float:
	if typeof(v) == TYPE_ARRAY:
		if v.size() != 3:
			return NAN
		var a = _integer(v[0])
		var b = _integer(v[1])
		var c = _integer(v[2])
		if a == null or b == null or c == null or a < 0 or b < 0 or c <= 0:
			return NAN
		return float(a) + float(b) / float(c)
	var ticks = _integer(v)
	if ticks == null or ticks < 0:
		return NAN
	return float(ticks) / float(res)


## JSON numbers arrive as floats; accept whole values as integers.
func _integer(v) -> Variant:
	if typeof(v) == TYPE_INT:
		return v
	if typeof(v) == TYPE_FLOAT and is_finite(v) and v == floorf(v):
		return int(v)
	return null


func _positive_int(v) -> int:
	var i = _integer(v)
	return i if i != null and i > 0 else 0


## Numbers may be written as JSON numbers or decimal strings (S13).
func _number(v) -> float:
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return float(v)
	if typeof(v) == TYPE_STRING and v.is_valid_float():
		return v.to_float()
	return NAN


func _opt_string(d: Dictionary, key: String) -> String:
	var v = d.get(key, "")
	return v if typeof(v) == TYPE_STRING else ""


func _fail(message: String) -> Variant:
	error = message
	return null
