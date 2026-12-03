extends SceneTree
## Renders the start menu, a moment of play and the result screen to PNGs so
## layouts can be checked at different window sizes without a device.
## Needs a display (use xvfb-run on CI or a server):
##   xvfb-run -a $GODOT --rendering-driver opengl3 --resolution 800x1280 \
##     -s tools/screenshot_play.gd -- <out_dir> <tag>

const CHART := "res://charts/first_steps.memon"
const DIFF := "ADV"
const MID_TIME := 11.3   # two holds running and markers on the way


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	var tag := args[1] if args.size() > 1 else "shot"
	DirAccess.make_dir_recursive_absolute(out)

	var menu: Node = load("res://scenes/start_menu.tscn").instantiate()
	root.add_child(menu)
	await _wait(1.2)
	menu._on_tile(0)   # select the first song
	await _wait(0.6)
	_shot(out.path_join(tag + "_menu.png"))
	menu.show_options()
	await _wait(1.2)
	_shot(out.path_join(tag + "_options.png"))
	menu.queue_free()
	await _frames(2)

	var settings: Node = load("res://scenes/settings.tscn").instantiate()
	root.add_child(settings)
	await _wait(1.5)
	_shot(out.path_join(tag + "_settings.png"))
	settings.queue_free()
	await _frames(2)

	var clock := FakeClock.new()
	var play: PlayScene = load("res://scenes/play.tscn").instantiate()
	play.chart_path = CHART
	play.difficulty = DIFF
	play.autoplay = true
	play.use_saved_settings = false
	play.clock_override = clock
	play.set_process(false)
	root.add_child(play)
	clock.time = -1.0
	while clock.time < MID_TIME:
		clock.advance(1.0 / 60.0)
		play.tick(int(clock.time * 1_000_000.0))
	await _frames(6)
	_shot(out.path_join(tag + "_play.png"))

	while not play.results.visible:
		clock.advance(1.0 / 60.0)
		play.tick(int(clock.time * 1_000_000.0))
	await _wait(1.0)
	_shot(out.path_join(tag + "_result.png"))
	play.queue_free()
	await _frames(2)

	var touch: Node = load("res://scenes/touch_test.tscn").instantiate()
	root.add_child(touch)
	await _frames(6)
	_shot(out.path_join(tag + "_touch_test.png"))
	quit()


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(path: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("saved ", path, " ", img.get_size())
