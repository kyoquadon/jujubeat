extends SceneTree
## Renders the chart recorder with a chart open and a few notes selected, to
## check the layout at different window sizes:
##   xvfb-run -a $GODOT --rendering-driver opengl3 --resolution 1920x1080 \
##     -s tools/screenshot_recorder.gd -- <out_dir> <tag>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://"
	var tag := args[1] if args.size() > 1 else "shot"
	DirAccess.make_dir_recursive_absolute(out)
	var rec: ChartRecorder = load("res://scenes/recorder/recorder.tscn").instantiate()
	root.add_child(rec)
	await process_frame
	rec.open_chart("res://charts/tempo_shift.memon")
	rec.timeline.select_only(rec.draft.ids_in_rect(4.0, 7.0, 0, 15))
	rec.timeline.playhead_beat = 5.0
	for i in 8:
		await process_frame
	root.get_texture().get_image().save_png(out.path_join(tag + "_recorder.png"))
	quit()
