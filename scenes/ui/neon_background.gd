class_name NeonBackground
extends ColorRect
## Full-screen animated neon backdrop (see neon_background.gdshader).

const SHADER := preload("res://scenes/ui/neon_background.gdshader")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Neon.BG
	var m := ShaderMaterial.new()
	m.shader = SHADER
	material = m


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
