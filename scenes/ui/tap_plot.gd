class_name TapPlot
extends Control
## Draws tap errors on a strip: early on the left, late on the right, the
## beat in the middle. The newest tap is largest; older taps fade.

var errors: Array[float] = []
var window := 0.150          ## seconds shown either side of the beat
var beat_phase := 0.0        ## 0..1 through the current beat, for the pulse


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	Neon.draw_panel(self, r, Color(Neon.CYAN, 0.6), Neon.PANEL, 0.3)
	var mid := r.size.x * 0.5
	var font := Neon.body_font()
	var fs := 13
	# The PERFECT window from the judge, shaded around the beat line.
	var pw := Judge.WINDOWS[0] / window * mid
	draw_rect(Rect2(mid - pw, 8, pw * 2.0, r.size.y - 30), Color(Neon.YELLOW, 0.08))
	for ms in [-100, -50, 50, 100]:
		var x: float = mid + ms / 1000.0 / window * mid
		draw_line(Vector2(x, 8), Vector2(x, r.size.y - 22), Color(Neon.DIM, 0.35), 1.0)
		draw_string(font, Vector2(x - 20, r.size.y - 6), "%+d" % ms, HORIZONTAL_ALIGNMENT_CENTER, 40, fs, Neon.DIM)
	var pulse := 1.0 - ease(beat_phase, 0.3)
	draw_line(Vector2(mid, 6), Vector2(mid, r.size.y - 22), Color(Neon.CYAN, 0.5 + 0.5 * pulse), 2.0 + 3.0 * pulse)
	draw_string(font, Vector2(6, r.size.y - 6), "EARLY", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Neon.DIM)
	draw_string(font, Vector2(r.size.x - 46, r.size.y - 6), "LATE", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Neon.DIM)
	var n := errors.size()
	var lane_h := r.size.y - 36
	for i in n:
		var e := clampf(errors[i], -window, window)
		var x := mid + e / window * mid
		var age := float(n - 1 - i) / maxf(n, 1)
		var y := 10 + lane_h * (0.5 + 0.35 * sin(i * 2.3))
		var c := MarkerSkin.GRADE_COLORS[Judge.grade_for_error(absf(errors[i]), Judge.WINDOWS)]
		draw_circle(Vector2(x, y), 4.0 + (4.0 if i == n - 1 else 0.0), Color(c, 1.0 - 0.7 * age))
