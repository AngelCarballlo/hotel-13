extends SceneTree

class TouchProbe extends Node:
	var touches := 0
	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch and event.pressed:
			touches += 1

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1

func _run() -> void:
	if not ResourceLoader.exists("res://ui/first_ride_hints.gd"):
		check(false, "Missing first-ride hints")
		quit(failures)
		return
	var prefs_path := "user://qa-hints-%d.cfg" % Time.get_ticks_usec()
	var pause = load("res://ui/pause_menu.gd").new(prefs_path)
	root.add_child(pause)
	var probe := TouchProbe.new()
	root.add_child(probe)
	var hint = pause.host.get_node_or_null("FirstRideHints")
	check(hint != null, "Pause HUD must mount tutorial hints")
	if hint == null:
		quit(failures)
		return

	hint.observe(0.35, &"walk", false)
	check(hint.visible and "Arrastra" in hint.get_node("Copy").text, "Teach movement on the beach")
	check(hint.mouse_filter == Control.MOUSE_FILTER_IGNORE and hint.get_node("Copy").mouse_filter == Control.MOUSE_FILTER_IGNORE, "Tips must not intercept drags")
	for size: Vector2 in [Vector2(960, 540), Vector2(320, 700)]:
		hint.place(size.x, 25.0)
		await process_frame
		var r: Rect2 = hint.get_rect()
		print(size, ": ", r)
		check(r.position.x >= 16 and r.end.x <= size.x - 16 and r.position.y >= 81 and r.end.y < size.y / 2.0, "Hint stays within safe margins in both orientations")
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.pressed = true
		event.position = hint.get_global_transform_with_canvas() * (hint.size * 0.5)
		root.push_input(event, true)
	check(probe.touches == 2, "A touch over the hint reaches gameplay at both widths")
	hint.observe(5.0, &"walk", false)
	check(not hint.visible, "Movement hint expires")
	hint.observe(5.0, &"swim", false)
	check(not hint.visible, "Never teach jump controls in water without the board")
	hint.observe(0.8, &"surf", false)
	check(hint.visible and "Mantén" in hint.get_node("Copy").text, "Teach crouch on the board")
	hint.observe(0.8, &"surf", true)
	check("suelta" in hint.get_node("Copy").text, "Teach the flick only after the actual gesture reaches crouch")
	hint.observe(0.20, &"wipeout", false)
	check(not hint.visible, "Hide the tip during falls")
	hint.observe(4.5, &"surf", true)
	check(not hint.visible, "Jump hint expires")

	pause.update_preferences()
	var stored := ConfigFile.new()
	stored.load(prefs_path)
	check(stored.get_value("surf", "first_ride_hints", 0) == 7, "Changing preferences must not erase seen hints")
	pause.queue_free()
	await process_frame
	pause = load("res://ui/pause_menu.gd").new(prefs_path)
	root.add_child(pause)
	hint = pause.host.get_node("FirstRideHints")
	hint.observe(0.50, &"walk", false)
	check(not hint.visible, "A new scene must not repeat already seen hints")
	pause.set_paused(true)
	pause.home.get_node("ResetHints").pressed.emit()
	hint.observe(0.50, &"walk", false)
	check(hint.visible, "Resetting tutorial lets me see the hints again")
	if failures == 0:
		print("PASS: tutorial context, unobstructed touch, persistence, and replay")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(prefs_path))
	quit(failures)
