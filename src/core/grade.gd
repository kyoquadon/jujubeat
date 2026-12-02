class_name Grade
extends RefCounted
## Judgement names, best first (docs/spec.md section 3, S2 and S5).

enum { PERFECT, GREAT, GOOD, POOR, MISS }

const COUNT := 5
const NAMES: Array[String] = ["PERFECT", "GREAT", "GOOD", "POOR", "MISS"]


static func name_of(grade: int) -> String:
	if grade < 0 or grade >= COUNT:
		return ""
	return NAMES[grade]
