extends SceneTree

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	var requested := "--perf" in OS.get_cmdline_user_args()
	var game: Node = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	var overlay: Node = game.get_node_or_null("PerfOverlay")
	if (overlay != null) != requested:
		printerr("FAIL: performance HUD must only exist when --perf is requested")
		quit(1)
		return
	if requested:
		var label: Label = overlay.find_child("PerformanceMetrics", true, false)
		if label == null or label.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			printerr("FAIL: enabled HUD must contain a click-through metrics label")
			quit(1)
			return
	print("perf_overlay: ok (requested=%s)" % requested)
	quit(0)
