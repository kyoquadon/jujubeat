class_name Judge
extends RefCounted
## Judges panel presses and releases against a chart. Pure logic: feed it song
## times from a Conductor (or a FakeClock in tests) and listen to the signals.
##
## Rules (docs/spec.md sections 1, 3 and 5):
## - A press judges the nearest unjudged note on that panel within the POOR
##   window. One press consumes at most one note. A press with no candidate
##   does nothing (no penalty is documented).
## - A note nobody pressed becomes MISS once the song passes note time + POOR.
## - Hold notes follow the spec section 5 ASSUMPTION; see release().

## Emitted once per note when its final grade is known. `error` is press time
## minus note time in seconds (negative = early), 0 for a MISS without a press.
signal note_judged(note: ChartNote, grade: int, error: float)
## Emitted when a hold's head is pressed; the hold resolves later.
signal hold_started(note: ChartNote, grade: int, error: float)

## Window half-widths in seconds, indexed by Grade (PERFECT, GREAT, GOOD, POOR).
## ASSUMPTION: docs/spec.md section 3 defaults. No reliable public source gives
## arcade windows; tune in playtests.
const WINDOWS: Array[float] = [0.050, 0.100, 0.150, 0.200]
## ASSUMPTION: alternative table from the fan simulator jujube (spec S17),
## for comparison in playtests.
const WINDOWS_JUJUBE: Array[float] = [0.040, 0.080, 0.160, 0.533]

enum State { WAITING, HOLDING, DONE }

var chart: Chart
var windows: Array[float]
var state := PackedInt32Array()       ## per note, a State value
var grades := PackedInt32Array()      ## per note, final grade or head grade while holding, -1 if none
var errors := PackedFloat64Array()    ## per note, press error in seconds
var judged_count := 0

var _by_panel: Array[PackedInt32Array] = []   # note indices per panel, time order
var _holding := PackedInt32Array()            # per panel, index of the held hold or -1
var _miss_cursor := 0


func _init(p_chart: Chart, p_windows: Array[float] = WINDOWS) -> void:
	chart = p_chart
	windows = p_windows
	var n := chart.note_count()
	state.resize(n)
	grades.resize(n)
	grades.fill(-1)
	errors.resize(n)
	_holding.resize(PanelGrid.COUNT)
	_holding.fill(-1)
	for p in PanelGrid.COUNT:
		_by_panel.append(PackedInt32Array())
	for note in chart.notes:
		_by_panel[note.panel].append(note.index)


## Grade for an absolute or signed timing error, or -1 if outside every window.
static func grade_for_error(error: float, p_windows: Array[float]) -> int:
	var e := absf(error)
	for g in p_windows.size():
		if e <= p_windows[g]:
			return g
	return -1


func is_finished() -> bool:
	return judged_count >= chart.note_count()


## Returns the grade given to the pressed note (head grade for a hold), or -1.
func press(panel: int, t: float) -> int:
	if panel < 0 or panel >= PanelGrid.COUNT:
		return -1
	var poor := windows[Grade.POOR]
	var best := -1
	var best_err := INF
	for i in _by_panel[panel]:
		var note := chart.notes[i]
		if note.time - t > poor:
			break
		if state[i] != State.WAITING:
			continue
		var err := t - note.time
		if absf(err) <= poor and absf(err) < absf(best_err):
			best = i
			best_err = err
	if best == -1:
		return -1
	var grade := grade_for_error(best_err, windows)
	var note := chart.notes[best]
	grades[best] = grade
	errors[best] = best_err
	if note.is_hold():
		state[best] = State.HOLDING
		_holding[panel] = best
		hold_started.emit(note, grade, best_err)
	else:
		_finish(best, grade)
	return grade


## ASSUMPTION (docs/spec.md section 5): releasing within the GOOD window of the
## tail, or later, keeps the head's grade. Releasing earlier gives POOR, or MISS
## if released before the head's GOOD window ended. A hold counts as one note.
func release(panel: int, t: float) -> void:
	if panel < 0 or panel >= PanelGrid.COUNT:
		return
	var i := _holding[panel]
	if i == -1:
		return
	var note := chart.notes[i]
	var good := windows[Grade.GOOD]
	if t >= note.end_time - good:
		_finish(i, grades[i])
	elif t < note.time + good:
		_finish(i, Grade.MISS)
	else:
		_finish(i, Grade.POOR)


## Call every frame (and before each press) with the current song time.
## Resolves holds held through their tail and turns overdue notes into MISS.
func update(t: float) -> void:
	for p in PanelGrid.COUNT:
		var i := _holding[p]
		if i != -1 and t >= chart.notes[i].end_time:
			_finish(i, grades[i])
	var poor := windows[Grade.POOR]
	while _miss_cursor < chart.note_count():
		var note := chart.notes[_miss_cursor]
		if state[_miss_cursor] != State.WAITING:
			_miss_cursor += 1
			continue
		if t > note.time + poor:
			errors[_miss_cursor] = 0.0
			_finish(_miss_cursor, Grade.MISS)
			_miss_cursor += 1
		else:
			break


func _finish(i: int, grade: int) -> void:
	var note := chart.notes[i]
	if _holding[note.panel] == i:
		_holding[note.panel] = -1
	state[i] = State.DONE
	grades[i] = grade
	judged_count += 1
	note_judged.emit(note, grade, errors[i])
