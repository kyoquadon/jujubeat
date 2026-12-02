class_name Score
extends RefCounted
## Score, shutter bonus, combo, rank and clear lamp, exactly per docs/spec.md
## section 4 (source S2, cross-checked with S1, S7 and S17).
## Integer maths only, so the floors match the formula exactly.

const NOTE_SCORE_MAX := 900000
const BONUS_MAX := 100000
const SHUTTER_MAX := 1024
const SHUTTER_N_CAP := 1024
const CLEAR_SCORE := 700000
const MAX_SCORE := 1000000
## Weights in tenths, indexed by Grade: PERFECT 1.0, GREAT 0.7, GOOD 0.4, POOR 0.1, MISS 0 (S2).
const WEIGHT_TENTHS: Array[int] = [10, 7, 4, 1, 0]
## Lowest score for each rank, best first (S1, S2).
const RANKS := [
	[1000000, "EXC"], [980000, "SSS"], [950000, "SS"], [900000, "S"],
	[850000, "A"], [800000, "B"], [700000, "C"], [500000, "D"], [0, "E"],
]

var note_count := 0
var counts := PackedInt32Array([0, 0, 0, 0, 0])
var shutter := 0
var combo := 0
var max_combo := 0
var early := 0
var late := 0

var _step_up := 0      # PERFECT, GREAT
var _step_good := 0
var _step_down := 0    # POOR, MISS


func _init(p_note_count: int) -> void:
	note_count = p_note_count
	var n := mini(SHUTTER_N_CAP, maxi(note_count, 1))
	_step_up = 2048 / n
	_step_good = 1024 / n
	_step_down = 8192 / n


## Records one judged note. `error` is press time minus note time.
func add(grade: int, error: float = 0.0) -> void:
	counts[grade] += 1
	match grade:
		Grade.PERFECT, Grade.GREAT:
			shutter += _step_up
		Grade.GOOD:
			shutter += _step_good
		_:
			shutter -= _step_down
	shutter = clampi(shutter, 0, SHUTTER_MAX)
	# ASSUMPTION (spec section 4): GOOD keeps the combo, POOR and MISS reset it.
	if grade <= Grade.GOOD:
		combo += 1
		max_combo = maxi(max_combo, combo)
	else:
		combo = 0
	# ASSUMPTION: FAST/SLOW is cosmetic (spec section 3); PERFECT and MISS are
	# not counted as early or late.
	if grade != Grade.PERFECT and grade != Grade.MISS:
		if error < 0.0:
			early += 1
		elif error > 0.0:
			late += 1


func count(grade: int) -> int:
	return counts[grade]


func judged() -> int:
	var n := 0
	for c in counts:
		n += c
	return n


## floor(floor(weighted * 1,000,000 / N) * 0.9), MISS adds zero (S2).
func note_score() -> int:
	if note_count <= 0:
		return 0
	var tenths := 0
	for g in Grade.COUNT:
		tenths += counts[g] * WEIGHT_TENTHS[g]
	var raw := tenths * 100000 / note_count   # = floor(weighted * 1e6 / N)
	return raw * 9 / 10


## floor(shutter * 100,000 / 1024) (S2).
func bonus() -> int:
	return shutter * BONUS_MAX / SHUTTER_MAX


func total() -> int:
	return note_score() + bonus()


func rank() -> String:
	return rank_for(total())


static func rank_for(points: int) -> String:
	for r in RANKS:
		if points >= r[0]:
			return r[1]
	return "E"


## Cleared at 700,000 or more; there is no life gauge (S1, S2, S7).
func is_clear() -> bool:
	return total() >= CLEAR_SCORE


## ASSUMPTION (spec section 4): every note judged, none POOR or MISS.
func is_full_combo() -> bool:
	return judged() == note_count and counts[Grade.POOR] == 0 and counts[Grade.MISS] == 0


func is_excellent() -> bool:
	return total() == MAX_SCORE


## Lamp names from S5. ASSUMPTION: a full combo below 700,000 still shows
## FAILED, because clearing needs the score.
func lamp() -> String:
	if is_excellent():
		return "EXCELLENT"
	if not is_clear():
		return "FAILED"
	if is_full_combo():
		return "FULL COMBO"
	return "CLEAR"
