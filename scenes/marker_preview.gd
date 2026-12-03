class_name MarkerPreview
extends Control
## Loops one marker on a single panel so the player can judge the style and
## speed before playing: approach for `lead` seconds, then a PERFECT burst.

var style := "orbit"
var lead := 0.6
const BURST := 0.33
const PAUSE := 0.25
var _t := 0.0


func _process(delta: float) -> void:
	_t = fmod(_t + delta, lead + BURST + PAUSE)
	queue_redraw()


func restart() -> void:
	_t = 0.0


func _draw() -> void:
	var side := minf(size.x, size.y)
	var r := Rect2((size - Vector2(side, side)) / 2.0, Vector2(side, side))
	Neon.draw_panel(self, r, Neon.CYAN, Neon.PANEL, 0.35)
	if _t < lead:
		MarkerSkin.draw_approach(self, r.grow(-side * 0.04), _t / lead, style)
	elif _t < lead + BURST:
		MarkerSkin.draw_burst(self, r.grow(-side * 0.04), 0, _t - lead, style)
