class_name PanelKeyMap
extends RefCounted
## Which keyboard key triggers which panel. Saved per device so a player can
## remap the 16 panels to any keys (the USB controller will use the defaults).

const DEFAULT_PATH := "user://keymap.cfg"
const SECTION := "panels"

var keys: Array[int] = []


func _init() -> void:
	reset()


func reset() -> void:
	keys = PanelGrid.DEFAULT_KEYS.duplicate()


func panel_for(keycode: int) -> int:
	if keycode == KEY_NONE:
		return -1
	return keys.find(keycode)


func key_for(panel: int) -> int:
	if panel < 0 or panel >= PanelGrid.COUNT:
		return KEY_NONE
	return keys[panel]


## Assigns `keycode` to `panel`. If another panel already used that key, the
## two panels swap keys so no key ever drives two panels.
func assign(panel: int, keycode: int) -> void:
	if panel < 0 or panel >= PanelGrid.COUNT or keycode == KEY_NONE:
		return
	var other := keys.find(keycode)
	if other != -1 and other != panel:
		keys[other] = keys[panel]
	keys[panel] = keycode


func label_for(panel: int) -> String:
	return OS.get_keycode_string(key_for(panel))


const SHORT_NAMES := {
	"Backspace": "Bksp", "BackSlash": "\\", "NumLock": "NumLk", "Enter": "Ent",
	"Escape": "Esc", "Delete": "Del", "Insert": "Ins", "PageUp": "PgUp",
	"PageDown": "PgDn", "CapsLock": "Caps", "Space": "Spc", "Shift": "Shft",
	"Ctrl": "Ctrl", "Alt": "Alt", "Tab": "Tab", "Home": "Home", "End": "End",
	"Kp Divide": "/", "Kp Multiply": "*", "Kp Subtract": "-", "Kp Add": "+",
	"Kp Enter": "KEnt", "Kp Period": ".", "Semicolon": ";", "Apostrophe": "'",
	"Comma": ",", "Period": ".", "Slash": "/", "Minus": "-", "Equal": "=",
	"BracketLeft": "[", "BracketRight": "]", "QuoteLeft": "`",
}


## At most 5 characters, for panel and lane labels ("Kp 7" -> "7").
func short_label_for(panel: int) -> String:
	var name := label_for(panel)
	if SHORT_NAMES.has(name):
		return SHORT_NAMES[name]
	if name.begins_with("Kp "):
		name = name.substr(3)
	return name.substr(0, 5)


func save(path: String = DEFAULT_PATH) -> Error:
	var cfg := ConfigFile.new()
	for i in PanelGrid.COUNT:
		cfg.set_value(SECTION, str(i), keys[i])
	return cfg.save(path)


## Loads a saved map. Missing or broken files leave the defaults in place.
func load_from(path: String = DEFAULT_PATH) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	var loaded: Array[int] = []
	for i in PanelGrid.COUNT:
		var k = cfg.get_value(SECTION, str(i), KEY_NONE)
		if typeof(k) != TYPE_INT or k == KEY_NONE or loaded.has(k):
			return false
		loaded.append(k)
	keys = loaded
	return true
