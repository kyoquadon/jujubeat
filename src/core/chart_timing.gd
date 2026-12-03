class_name ChartTiming
extends RefCounted
## Tempo map: converts between beats and seconds with BPM changes.
## `offset` is the time in seconds at which beat 0 occurs in the audio file
## (memon 1.0.0 timing.offset, docs/spec.md section 6). Times returned here are
## on that audio-file timeline. Beats before the first BPM event use the first BPM.

var offset := 0.0
var _beats := PackedFloat64Array()   # start beat of each tempo segment, ascending
var _bpms := PackedFloat64Array()
var _secs := PackedFloat64Array()    # seconds after beat 0 at each segment start


## `bpm_events` is an array of [beat, bpm] pairs in any order. Beats must be
## unique and BPMs positive; MemonLoader checks this before building one.
func _init(p_offset: float = 0.0, bpm_events: Array = [[0.0, 120.0]]) -> void:
	offset = p_offset
	var events := bpm_events.duplicate()
	events.sort_custom(func(a, b): return a[0] < b[0])
	for e in events:
		_beats.append(float(e[0]))
		_bpms.append(float(e[1]))
	_secs.resize(_beats.size())
	if _beats.is_empty():
		return
	_secs[0] = _beats[0] * 60.0 / _bpms[0]
	for i in range(1, _beats.size()):
		_secs[i] = _secs[i - 1] + (_beats[i] - _beats[i - 1]) * 60.0 / _bpms[i - 1]


func beat_to_seconds(beat: float) -> float:
	var i := _segment_for_beat(beat)
	return offset + _secs[i] + (beat - _beats[i]) * 60.0 / _bpms[i]


func seconds_to_beat(seconds: float) -> float:
	var s := seconds - offset
	var i := 0
	for k in range(1, _secs.size()):
		if _secs[k] <= s:
			i = k
		else:
			break
	return _beats[i] + (s - _secs[i]) * _bpms[i] / 60.0


func bpm_at(beat: float) -> float:
	return _bpms[_segment_for_beat(beat)]


## Number of tempo changes after the starting tempo.
func bpm_change_count() -> int:
	return maxi(_bpms.size() - 1, 0)


func _segment_for_beat(beat: float) -> int:
	var i := 0
	for k in range(1, _beats.size()):
		if _beats[k] <= beat:
			i = k
		else:
			break
	return i


## The tempo map as [beat, bpm] pairs in beat order, for editors that rebuild it.
func bpm_events() -> Array:
	var out := []
	for i in _beats.size():
		out.append([_beats[i], _bpms[i]])
	return out
