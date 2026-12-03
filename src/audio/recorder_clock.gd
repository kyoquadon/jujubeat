class_name RecorderClock
extends RefCounted
## Playback clock for the chart recorder: play, pause, seek and slow-down.
##
## Time is in audio-file seconds, the same timeline as ChartTiming. Slowing
## down sets `pitch_scale` on the players (which also lowers the pitch) and a
## pitch-shift effect on the recorder bus raises it back, so half speed still
## sounds in tune. When paused, time stays where it stopped.

const BUS_NAME := "Recorder"

var players: Array[AudioStreamPlayer] = []
var speed := 1.0
var playing := false

var _paused_at := 0.0
var _last := -INF
var _bus := -1


func _init(p_players: Array[AudioStreamPlayer] = []) -> void:
	players = p_players


## Creates (once) the bus that keeps the pitch right at slower speeds and
## routes every player through it.
func setup_bus() -> void:
	_bus = AudioServer.get_bus_index(BUS_NAME)
	if _bus == -1:
		AudioServer.add_bus()
		_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_bus, BUS_NAME)
		AudioServer.set_bus_send(_bus, "Master")
		var shift := AudioEffectPitchShift.new()
		shift.oversampling = 8
		shift.fft_size = AudioEffectPitchShift.FFT_SIZE_2048
		AudioServer.add_bus_effect(_bus, shift)
	for p in players:
		p.bus = BUS_NAME
	_apply_speed()


func set_speed(value: float) -> void:
	var t := now()
	speed = clampf(value, 0.25, 2.0)
	_apply_speed()
	if playing:
		_start_players(t)


func play() -> void:
	if playing:
		return
	playing = true
	_start_players(_paused_at)


func pause() -> void:
	if not playing:
		return
	_paused_at = now()
	playing = false
	for p in players:
		p.stop()


func toggle() -> void:
	if playing:
		pause()
	else:
		play()


func seek(seconds: float) -> void:
	seconds = clampf(seconds, 0.0, length() if length() > 0.0 else seconds)
	_paused_at = seconds
	_last = -INF
	if playing:
		_start_players(seconds)


## Length of the longest stream, or 0 when nothing is loaded.
func length() -> float:
	var l := 0.0
	for p in players:
		if p.stream != null:
			l = maxf(l, p.stream.get_length())
	return l


func now() -> float:
	if not playing:
		return _paused_at
	var main := _main_player()
	if main == null or not main.playing:
		# Reached the end of the audio: stop there.
		_paused_at = maxf(_last, 0.0) if main != null else _paused_at
		playing = false
		return _paused_at
	var since_mix := AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency() \
		- effect_latency()
	var t := main.get_playback_position() + since_mix * speed
	t = maxf(t, _last)
	_last = t
	return t


## Extra delay (real seconds) the pitch-shift effect adds when slowed down.
## It buffers one FFT frame (2048 samples) before sound comes out; measured
## about 50 ms at 44.1 kHz. Without this, the playhead ran ahead of the sound
## at 75% and 50% and recorded notes landed late.
func effect_latency() -> float:
	if is_equal_approx(speed, 1.0) or _bus == -1:
		return 0.0
	return 2048.0 / AudioServer.get_mix_rate()


func _main_player() -> AudioStreamPlayer:
	for p in players:
		if p.stream != null:
			return p
	return null


func _start_players(from: float) -> void:
	_last = -INF
	for p in players:
		if p.stream != null:
			p.pitch_scale = speed
			p.play(from)


func _apply_speed() -> void:
	if _bus == -1:
		return
	var shift := AudioServer.get_bus_effect(_bus, 0) as AudioEffectPitchShift
	if shift != null:
		shift.pitch_scale = 1.0 / speed
	AudioServer.set_bus_effect_enabled(_bus, 0, not is_equal_approx(speed, 1.0))
