class_name GameSettings
extends RefCounted
## Player options saved per device.

const DEFAULT_PATH := "user://settings.cfg"

## Audio offset in ms. Positive when sound reaches the player late (see Conductor).
var offset_ms := 0
var autoplay := false


func load_from(path: String = DEFAULT_PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	offset_ms = int(cfg.get_value("play", "offset_ms", 0))
	autoplay = bool(cfg.get_value("play", "autoplay", false))


func save(path: String = DEFAULT_PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("play", "offset_ms", offset_ms)
	cfg.set_value("play", "autoplay", autoplay)
	return cfg.save(path)
