class_name AudioClock
extends RefCounted
## Song clock that follows the audio hardware, for Conductor.
##
## Timeline: audio-file seconds. During the lead-in (count-in) before the audio
## starts the time is negative and runs on the system timer. Once the player is
## playing, time comes from the audio position:
##   get_playback_position() + time_since_last_mix() - output_latency()
## After the stream ends the system timer takes over again so results can show.

var player: AudioStreamPlayer
var lead_in := 3.0

var _start_usec := -1
var _audio_started := false
var _audio_ended := false
var _end_time := 0.0
var _end_usec := 0
var _last := -INF


func _init(p_player: AudioStreamPlayer, p_lead_in: float = 3.0) -> void:
	player = p_player
	lead_in = p_lead_in


## Begins the lead-in now. Call update() every frame afterwards.
func start(now_usec: int = Time.get_ticks_usec()) -> void:
	_start_usec = now_usec
	_audio_started = false
	_audio_ended = false
	_last = -INF


func is_started() -> bool:
	return _start_usec >= 0


## Starts the audio when the lead-in is over and notices when it has ended.
func update(now_usec: int = Time.get_ticks_usec()) -> void:
	if _start_usec < 0:
		return
	if not _audio_started and _elapsed(now_usec) >= lead_in:
		_audio_started = true
		if player != null and player.stream != null:
			player.play()
		else:
			_mark_ended(now_usec, 0.0)
	elif _audio_started and not _audio_ended and player != null and not player.playing:
		_mark_ended(now_usec, _last)


func now() -> float:
	return now_at(Time.get_ticks_usec())


func now_at(usec: int) -> float:
	if _start_usec < 0:
		return -lead_in
	var t: float
	if not _audio_started:
		t = _elapsed(usec) - lead_in
	elif _audio_ended:
		t = _end_time + float(usec - _end_usec) / 1_000_000.0
	else:
		t = player.get_playback_position() + AudioServer.get_time_since_last_mix() \
			- AudioServer.get_output_latency()
	# The audio position moves in mix-sized steps and starts at minus the
	# output latency, so never let song time run backwards.
	t = maxf(t, _last)
	_last = t
	return t


func _elapsed(usec: int) -> float:
	return float(usec - _start_usec) / 1_000_000.0


func _mark_ended(now_usec: int, at_time: float) -> void:
	_audio_ended = true
	_end_time = maxf(at_time, 0.0)
	_end_usec = now_usec
