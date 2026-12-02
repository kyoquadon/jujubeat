class_name FakeClock
extends RefCounted
## A song clock that only moves when told to. Used by tests and the autoplay
## bot so timing logic runs without audio. Any clock passed to Conductor needs
## a `now() -> float` method returning seconds on the audio-file timeline.

var time := 0.0


func now() -> float:
	return time


func advance(seconds: float) -> void:
	time += seconds
