class_name StemSet
extends RefCounted
## The stems and analysis made by tools/stems/split_stems.py for one song:
##   My Song.mp3
##   My Song.stems/drums.ogg bass.ogg vocals.ogg other.ogg analysis.json
## analysis.json holds per-track loudness (0..255 at `rate` values per second),
## detected hits in seconds, and a tempo estimate.

const SUFFIX := ".stems"
const ORDER: Array[String] = ["drums", "bass", "vocals", "other"]
const EXTS: Array[String] = ["ogg", "wav", "mp3"]

var dir := ""
var streams := {}          ## name -> AudioStream, in ORDER
var rate := 100
var envelopes := {}        ## name -> PackedByteArray (includes "mix")
var onsets := {}           ## name -> PackedFloat32Array of seconds
var tempo_bpm := 0.0       ## 0 when there is no estimate
var tempo_offset := 0.0
## Likely tempos, best first: [{bpm, offset}]. Detection can pick half,
## double or 2/3 of the real tempo, so the player chooses among these.
var tempo_candidates: Array[Dictionary] = []


static func dir_for(audio_path: String) -> String:
	return audio_path.get_base_dir().path_join(audio_path.get_file().get_basename() + SUFFIX)


## Loads the stems for a song. Returns false if the song has none.
func load_for(audio_path: String, load_audio := true) -> bool:
	dir = dir_for(audio_path)
	streams.clear()
	envelopes.clear()
	onsets.clear()
	tempo_bpm = 0.0
	# analysis.json is written last, so a folder without it is an unfinished
	# or crashed split: ignore it rather than load broken tracks.
	if not FileAccess.file_exists(dir.path_join("analysis.json")):
		return false
	if load_audio:
		for name in ORDER:
			for ext in EXTS:
				var p := dir.path_join(name + "." + ext)
				if FileAccess.file_exists(p):
					var s := _load_stream(p)
					if s != null:
						streams[name] = s
					break
	_load_analysis(dir.path_join("analysis.json"))
	return not streams.is_empty() or not envelopes.is_empty()


## Track names that have a loudness envelope, mix first.
func envelope_names() -> Array[String]:
	var out: Array[String] = []
	if envelopes.has("mix"):
		out.append("mix")
	for n in ORDER:
		if envelopes.has(n):
			out.append(n)
	return out


func _load_analysis(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		return
	rate = int(data.get("rate", 100))
	var tracks: Dictionary = data.get("tracks", {})
	for name in tracks:
		var t: Dictionary = tracks[name]
		envelopes[name] = PackedByteArray(t.get("env", []))
		onsets[name] = PackedFloat32Array(t.get("onsets", []))
	var tempo: Dictionary = data.get("tempo_estimate", {})
	tempo_bpm = float(tempo.get("bpm", 0.0))
	tempo_offset = float(tempo.get("offset", 0.0))
	for c in data.get("tempo_candidates", []):
		tempo_candidates.append({"bpm": float(c.get("bpm", 0.0)), "offset": float(c.get("offset", 0.0))})
	if tempo_candidates.is_empty() and tempo_bpm > 0.0:
		tempo_candidates.append({"bpm": tempo_bpm, "offset": tempo_offset})


static func _load_stream(path: String) -> AudioStream:
	match path.get_extension().to_lower():
		"ogg": return AudioStreamOggVorbis.load_from_file(path)
		"wav": return AudioStreamWAV.load_from_file(path)
		"mp3": return AudioStreamMP3.load_from_file(path)
	return null
