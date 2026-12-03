class_name HighScores
extends RefCounted
## Best result per chart and difficulty, saved on the device.
## Keyed by the chart's file name (not its folder), so records follow a song
## between the PC and the tablet.

const DEFAULT_PATH := "user://scores.cfg"
const LAMP_ORDER: Array[String] = ["FAILED", "CLEAR", "FULL COMBO", "EXCELLENT"]

var _cfg := ConfigFile.new()
var _path := DEFAULT_PATH


func load_from(path: String = DEFAULT_PATH) -> void:
	_path = path
	_cfg = ConfigFile.new()
	_cfg.load(path)   # a missing file just means no records yet


static func key_for(chart_path: String, difficulty: String) -> String:
	return "%s|%s" % [chart_path.get_file().to_lower(), difficulty]


## {score, rank, lamp, plays}, or an empty Dictionary if never played.
func best(chart_path: String, difficulty: String) -> Dictionary:
	var k := key_for(chart_path, difficulty)
	if not _cfg.has_section(k):
		return {}
	return {
		"score": int(_cfg.get_value(k, "score", 0)),
		"rank": str(_cfg.get_value(k, "rank", "")),
		"lamp": str(_cfg.get_value(k, "lamp", "")),
		"plays": int(_cfg.get_value(k, "plays", 0)),
	}


## Records a finished play. Returns true if the score is a new best.
## The lamp keeps the best ever reached, even on a lower-scoring play.
func submit(chart_path: String, difficulty: String, score: int, rank: String, lamp: String) -> bool:
	var k := key_for(chart_path, difficulty)
	var old := best(chart_path, difficulty)
	var is_new := old.is_empty() or score > int(old.score)
	_cfg.set_value(k, "plays", int(old.get("plays", 0)) + 1)
	if is_new:
		_cfg.set_value(k, "score", score)
		_cfg.set_value(k, "rank", rank)
	if old.is_empty() or LAMP_ORDER.find(lamp) > LAMP_ORDER.find(str(old.lamp)):
		_cfg.set_value(k, "lamp", lamp)
	_cfg.save(_path)
	return is_new
