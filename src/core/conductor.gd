class_name Conductor
extends RefCounted
## Song position for judgement and drawing. Reads time from a clock object
## (AudioClock in play, FakeClock in tests), never from frame time, and applies
## the player's offset.
##
## `user_offset_ms` > 0 means the sound reaches the player late (for example
## Bluetooth audio), so notes are judged that much later.

var clock: Object
var user_offset_ms := 0.0

var _anchor_time := 0.0
var _anchor_usec := 0


func _init(p_clock: Object) -> void:
	clock = p_clock


## Current song time in seconds on the chart's (audio-file) timeline.
func song_time() -> float:
	return clock.now() - user_offset_ms / 1000.0


## Call once per frame with Time.get_ticks_usec(). Remembers the pairing so
## input events stamped between frames can be placed on the song timeline.
func sample(now_usec: int) -> float:
	_anchor_time = song_time()
	_anchor_usec = now_usec
	return _anchor_time


## Song time of an input event stamped with Time.get_ticks_usec().
func time_at_usec(usec: int) -> float:
	return _anchor_time + float(usec - _anchor_usec) / 1_000_000.0
