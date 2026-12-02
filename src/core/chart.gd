class_name Chart
extends RefCounted
## One playable difficulty: a tempo map plus notes sorted by time, then panel.

var difficulty := ""
var level := ""          ## as written in the file, for display ("7", "10.9")
var timing: ChartTiming
var notes: Array[ChartNote] = []


func note_count() -> int:
	return notes.size()


## Time of the last head or tail, in seconds.
func last_time() -> float:
	var t := 0.0
	for n in notes:
		t = maxf(t, n.end_time)
	return t


func first_time() -> float:
	return notes[0].time if not notes.is_empty() else 0.0
