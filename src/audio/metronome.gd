class_name Metronome
extends RefCounted
## Builds a click track for a chart in code, so test charts need no audio file
## (original, generated at runtime; see docs/licences.md).

const CLICK_SECONDS := 0.03
const ACCENT_HZ := 1320.0
const CLICK_HZ := 880.0
const AMPLITUDE := 0.5
## Cosmetic: accent every 4th beat, counted from beat 0.
const BEATS_PER_BAR := 4


## Times in seconds of every whole beat from audio time 0 up to `duration`.
static func click_times(timing: ChartTiming, duration: float) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	var beat := ceilf(timing.seconds_to_beat(0.0) - 0.000001)
	while true:
		var t := timing.beat_to_seconds(beat)
		if t >= duration:
			break
		if t >= 0.0:
			out.append(t)
		beat += 1.0
	return out


## 16-bit mono PCM, silent except for short decaying sine clicks.
static func build(timing: ChartTiming, duration: float, mix_rate: int = 44100) -> AudioStreamWAV:
	var total := int(ceilf(duration * mix_rate))
	var data := PackedByteArray()
	data.resize(total * 2)   # zero-filled: silence
	var click_len := int(CLICK_SECONDS * mix_rate)
	var times := click_times(timing, duration)
	for k in times.size():
		var beat_number := int(roundf(timing.seconds_to_beat(times[k])))
		var hz := ACCENT_HZ if posmod(beat_number, BEATS_PER_BAR) == 0 else CLICK_HZ
		var start := int(roundf(times[k] * mix_rate))
		for i in click_len:
			var s := start + i
			if s >= total:
				break
			var env := 1.0 - float(i) / click_len
			var v := sin(TAU * hz * i / mix_rate) * env * env * AMPLITUDE
			data.encode_s16(s * 2, int(v * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mix_rate
	wav.stereo = false
	wav.data = data
	return wav
