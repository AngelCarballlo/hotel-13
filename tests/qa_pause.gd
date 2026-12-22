extends SceneTree
## Runs in the actual event pipeline. No renderer or connected peripheral is needed.

class PlayProbe extends Node:
	var touch_begins := 0
	var mouse_begins := 0
	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventScreenTouch and event.pressed:
			touch_begins += 1
		elif event is InputEventMouseButton and event.pressed:
			mouse_begins += 1

var failures: PackedStringArray = []
var transitions: Array[bool] = []
var mutes: Array[bool] = []
var zoom_changes: Array[float] = []
var restarts := 0

func check(condition: bool, detail: String) -> void:
	if not condition:
		failures.append(detail)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	if not ResourceLoader.exists("res://ui/pause_menu.gd"):
		printerr("FAIL: pause menu does not exist")
		quit(1)
		return
	var play := PlayProbe.new()
	var prefs_path := "user://qa-surf-pause-%d.cfg" % Time.get_ticks_usec()
	var hud: CanvasLayer = load("res://ui/pause_menu.gd").new(prefs_path)
	root.add_child(play)
	root.add_child(hud)
	hud.connect("paused_toggled", func(v: bool): transitions.append(v))
	hud.connect("muted_toggled", func(v: bool): mutes.append(v))
	hud.connect("restart_requested", func(): restarts += 1)
	await process_frame
	await process_frame
	var pause_button: Button = hud.find_child("PauseButton", true, false)
	var resume: Button = hud.find_child("Resume", true, false)
	var settings: Button = hud.find_child("Settings", true, false)
	var restart: Button = hud.find_child("Restart", true, false)
	var mute_button: Button = hud.find_child("Mute", true, false)
	check(pause_button.is_visible_in_tree() and not resume.is_visible_in_tree(), "only the pause button starts visible")
	check(pause_button.size.x >= 44 and pause_button.size.y >= 44, "pause button has a finger-sized hit target")
	var field := Vector2(70, 75)
	touch(field, true)
	touch(field, false)
	check(play.touch_begins == 1, "transparent HUD does not intercept surfing gestures")
	tap(center(pause_button))
	check(paused and resume.is_visible_in_tree(), "single finger opens pause while riding")
	check(play.touch_begins == 1, "pause touch did not start a surf gesture")
	await process_frame
	var closer: Button = hud.find_child("CameraCloser", true, false)
	var farther: Button = hud.find_child("CameraFarther", true, false)
	if closer == null or farther == null:
		printerr("FAIL: missing distance controls on pause")
		quit(1)
		return
	hud.zoom_changed.connect(func(value: float): zoom_changes.append(value))
	check(closer.size.y >= 44 and farther.size.y >= 44, "camera controls have usable touch targets")
	tap(center(farther))
	check(zoom_changes.size() == 1 and is_equal_approx(hud.zoom_factor, 1.15), "a complete tap changes one distance step")
	touch(center(closer),true)
	touch(center(farther),false)
	check(zoom_changes.size() == 1, "sliding across buttons does not change distance")
	mouse_click(center(closer))
	check(is_equal_approx(hud.zoom_factor,1.0), "opposite mouse click undoes one touch step")
	for i in 32: tap(center(farther))
	check(is_equal_approx(hud.zoom_factor,3.0) and farther.disabled, "distance stops at the playable far limit")
	for i in 32: tap(center(closer))
	check(is_equal_approx(hud.zoom_factor,0.55) and closer.disabled, "distance stops at the safe close limit")
	tap(center(farther))
	check(is_equal_approx(hud.zoom_factor,0.70), "can leave either limit")
	tap(center(settings))
	await process_frame
	check(mute_button.is_visible_in_tree(), "settings opens while physics is stopped")
	tap(center(mute_button))
	check(mutes.size() == 1, "mute emits once per touch")
	var fps_button: Button = hud.find_child("Cap", true, false)
	var detail_button: Button = hud.find_child("Resolution", true, false)
	tap(center(fps_button)); tap(center(detail_button))
	check(Engine.max_fps == 30 and is_equal_approx(root.scaling_3d_scale, 0.72), "settings change the engine frame cap and render scale")
	var saved := ConfigFile.new()
	check(saved.load(prefs_path) == OK and saved.get_value("surf", "fps_cap", 0) == 30 and saved.get_value("surf", "low_resolution", false), "settings persist in the active profile")
	var restored: CanvasLayer = load("res://ui/pause_menu.gd").new(prefs_path)
	root.add_child(restored)
	check(is_equal_approx(restored.zoom_factor,0.70), "next launch restores distance alongside other settings")
	restored.free()
	escape()
	await process_frame
	check(paused and resume.is_visible_in_tree(), "Escape from settings goes back to pause")
	mouse_click(center(resume))
	check(not paused and transitions == [true, false], "mouse resume emits one transition per change")
	check(play.mouse_begins == 0, "resuming did not start a mouse gesture")
	mouse_click(center(pause_button))
	await process_frame
	mouse_click(center(restart))
	check(not paused and restarts == 1, "return to beach unpauses and signals exactly once")
	escape()
	check(paused, "Escape pauses")
	escape()
	check(not paused, "Escape resumes even while the SceneTree is paused")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(prefs_path))
	hud.queue_free()
	play.queue_free()
	if not failures.is_empty():
		for failure in failures: printerr("FAIL: ", failure)
		quit(1)
	else:
		print("PASS pause: minimal HUD; free play; touch and mouse capture; settings, mute, Escape and beach return")
		quit(0)

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * 0.5)

func touch(point: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = point
	e.pressed = down
	root.push_input(e, true)

func tap(point: Vector2) -> void:
	touch(point, true)
	touch(point, false)

func mouse_click(point: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = point
		e.global_position = point
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		root.push_input(e, true)

func escape() -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_ESCAPE
		e.pressed = down
		root.push_input(e, true)
