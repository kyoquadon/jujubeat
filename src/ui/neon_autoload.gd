extends Node
## Applies the Neon theme to the whole game at start-up (autoload "NeonUI").


func _ready() -> void:
	get_tree().root.theme = Neon.theme()
