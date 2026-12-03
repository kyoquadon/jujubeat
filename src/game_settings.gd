class_name GameSettings
extends RefCounted
## Player options saved per device.

const DEFAULT_PATH := "user://settings.cfg"

## Audio offset in ms. Positive when sound reaches the player late (see Conductor).
var offset_ms := 0
var autoplay := false
## Note marker look (MarkerSkin.STYLES) and how long a marker shows before its
## note, in ms. ASSUMPTION: 600 ms default (docs/spec.md section 2).
var marker_style := "orbit"
var marker_lead_ms := 600

const LEAD_MIN := 300
const LEAD_MAX := 1500
const LEAD_STEP := 50


func load_from(path: String = DEFAULT_PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	offset_ms = int(cfg.get_value("play", "offset_ms", 0))
	autoplay = bool(cfg.get_value("play", "autoplay", false))
	var style := str(cfg.get_value("marker", "style", "orbit"))
	marker_style = style if MarkerSkin.STYLES.has(style) else "orbit"
	marker_lead_ms = clampi(int(cfg.get_value("marker", "lead_ms", 600)), LEAD_MIN, LEAD_MAX)


func save(path: String = DEFAULT_PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("play", "offset_ms", offset_ms)
	cfg.set_value("play", "autoplay", autoplay)
	cfg.set_value("marker", "style", marker_style)
	cfg.set_value("marker", "lead_ms", marker_lead_ms)
	return cfg.save(path)
