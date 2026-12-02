class_name Autoplay
extends RefCounted
## A bot that presses every note at its exact time and holds every hold to its
## tail. Used as the regression test (every chart must score 1,000,000) and as
## a demo mode in the play scene.

## How long the bot keeps a tap pressed. Cosmetic: tap release is not judged.
const TAP_HOLD := 0.05

var events: Array[Dictionary] = []
var _cursor := 0


func _init(chart: Chart) -> void:
	events = events_for(chart)


## Press and release events, sorted by time. At equal times releases come
## first, so a panel can be released and pressed again on the same instant.
## Each event: {time: float, panel: int, down: bool}.
static func events_for(chart: Chart) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var next_on_panel := {}   # panel -> time of the following note
	for i in range(chart.note_count() - 1, -1, -1):
		var n := chart.notes[i]
		var up := n.end_time
		if not n.is_hold():
			var gap: float = next_on_panel.get(n.panel, INF) - n.time
			up = n.time + minf(TAP_HOLD, gap * 0.5)
		out.append({"time": n.time, "panel": n.panel, "down": true})
		out.append({"time": up, "panel": n.panel, "down": false})
		next_on_panel[n.panel] = n.time
	out.sort_custom(func(a, b):
		if a.time != b.time:
			return a.time < b.time
		return (not a.down) and b.down)
	return out


## Events due at or before `t` that were not returned yet.
func poll(t: float) -> Array[Dictionary]:
	var due: Array[Dictionary] = []
	while _cursor < events.size() and events[_cursor].time <= t:
		due.append(events[_cursor])
		_cursor += 1
	return due


## Plays a whole chart through a Judge on a FakeClock in 60 fps steps and
## returns the final Score.
static func play(chart: Chart, windows: Array[float] = Judge.WINDOWS, step: float = 1.0 / 60.0) -> Score:
	var clock := FakeClock.new()
	var conductor := Conductor.new(clock)
	var judge := Judge.new(chart, windows)
	var score := Score.new(chart.note_count())
	judge.note_judged.connect(func(_note, grade, error): score.add(grade, error))
	var bot := Autoplay.new(chart)
	clock.time = chart.first_time() - 1.0
	var end := chart.last_time() + 1.0
	while clock.time <= end and not judge.is_finished():
		clock.advance(step)
		for e in bot.poll(conductor.song_time()):
			judge.update(e.time)
			if e.down:
				judge.press(e.panel, e.time)
			else:
				judge.release(e.panel, e.time)
		judge.update(conductor.song_time())
	return score
