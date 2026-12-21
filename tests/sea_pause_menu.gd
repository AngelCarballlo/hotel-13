extends SceneTree
## A real stage + InputEvents through the viewport: no direct menu signals or sea setter.
const STAGE := preload("res://main.tscn")
const FIELD := preload("res://ocean/wave_field.gd")
const STEP := 1.0 / 60.0

var failures := PackedStringArray()
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, failure: String) -> void:
	checks += 1
	if not ok:
		failures.append(failure)

func _run() -> void:
	var world := STAGE.instantiate()
	root.add_child(world)
	current_scene = world
	world.set_physics_process(false)
	var hud: CanvasLayer = world.pause_menu
	var prefs_path := "user://qa-sea-pause-%d.cfg" % Time.get_ticks_usec()
	hud.preference_file = prefs_path
	await layout()
	var pause_button: Button = hud.find_child("PauseButton", true, false)
	var settings: Button = hud.find_child("Settings", true, false)
	var sea: Button = hud.find_child("SeaConditions", true, false)
	var reason: Label = hud.find_child("DrySandNotice", true, false)
	check(sea != null and reason != null, "Ajustes must expose the ocean presets and why they can be unavailable")
	if sea == null or reason == null:
		quit_with_result()
		return
	check(pause_button.is_visible_in_tree() and not sea.is_visible_in_tree(), "the preset is never HUD")
	mouse_click(center(pause_button))
	await layout()
	tap(center(settings))
	await layout()
	check(paused and sea.is_visible_in_tree() and not sea.disabled and not reason.is_visible_in_tree(),
		"mouse + touch open an enabled control only in paused settings on dry sand")
	check(sea.focus_mode == Control.FOCUS_ALL and sea.text == "Oleaje: Serie viva",
		"the native, keyboard-focusable control reports the initial live setting")
	var t: float = world.sim_time
	var rider: Transform3D = world.rider.global_transform
	var camera: Transform3D = world.chase.global_transform
	var wave_before := FIELD.sample_height(0.0, FIELD.crest_z(0.0,t), t)
	touch(center(sea), true)
	check(world.sea_conditions == &"live", "a touch-down alone cannot request a new sea")
	touch(center(sea) + Vector2(300,0), false)
	check(world.sea_conditions == &"live", "a touch canceled outside the row cannot change waves")
	tap(center(sea))
	check(world.sea_conditions == &"calm" and sea.text == "Oleaje: Mar suave" and FIELD.severity < 0.3,
		"a complete touch selects a physical calm preset exactly once")
	check(wave_before - FIELD.sample_height(0.0, FIELD.crest_z(0.0,t), t) > 0.9,
		"the visible choice is connected to different physical water, not merely text")
	check(paused and world.sim_time == t and world.rider.global_transform == rider and world.chase.global_transform == camera,
		"selecting from settings keeps the board, camera, clock and pause in place")
	mouse_click(center(sea))
	check(world.sea_conditions == &"live" and FIELD.severity == 0.55 and sea.text == "Oleaje: Serie viva",
		"mouse shares the same path, changing back once")
	sea.grab_focus()
	key_tap(KEY_ENTER)
	check(world.sea_conditions == &"calm" and FIELD.severity < 0.3,
		"native keyboard activation can select a preset as well")

	var back: Button = hud.find_child("Back", true, false)
	var resume: Button = hud.find_child("Resume", true, false)
	tap(center(back))
	await layout()
	tap(center(resume))
	await layout()
	check(not paused and not sea.is_visible_in_tree(), "continuing hides the preset again")
	# Enter the sea with real touch and production physics, no test-only position set.
	var start := root.get_visible_rect().size * Vector2(.41,.70)
	touch(start, true)
	var destination := start - Vector2(0,162)
	for i in 180:
		var render_drag := InputEventScreenDrag.new()
		render_drag.index = 0
		render_drag.position = destination
		root.push_input(render_drag, true)
		world._physics_process(STEP)
		if world.rider.state != &"walk":
			break
	touch(destination, false)
	check(world.rider.state != &"walk", "route actually reached water through the gesture pipeline")
	tap(center(pause_button))
	await layout()
	mouse_click(center(settings))
	await layout()
	check(paused and sea.disabled and reason.is_visible_in_tree() and reason.text.contains("arena seca")
		and sea.text == "Oleaje: Mar suave", "while afloat the row keeps the current value and says why it is locked")
	t = world.sim_time
	rider = world.rider.global_transform
	var velocity: Vector3 = world.rider.velocity
	camera = world.chase.global_transform
	var wet_field := FIELD.sample_height(0.0, -30.0, t)
	tap(center(sea))
	mouse_click(center(sea))
	check(paused and world.sea_conditions == &"calm" and world.sim_time == t
		and world.rider.global_transform == rider and world.rider.velocity == velocity
		and world.chase.global_transform == camera and FIELD.sample_height(0.0,-30.0,t) == wet_field,
		"touch and mouse attempts afloat leave clock, rider, velocity, camera and water unchanged")
	check(not FileAccess.file_exists(prefs_path), "the session preset does not write preferences")

	var previous_size := root.size
	var previous_scaling := root.content_scale_mode
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(568,320)
	await layout()
	var button_bottom := back.get_global_transform_with_canvas() * back.size
	check(root.get_visible_rect().has_point(button_bottom) and sea.size.y >= 44,
		"the locked notice fits a 568×320 landscape without clipping Volver or shrinking the touch target")
	root.content_scale_mode = previous_scaling
	root.size = previous_size
	await layout()

	tap(center(back))
	await layout()
	var restart: Button = hud.find_child("Restart", true, false)
	var old_playbacks := playback_refs(world.sound)
	mouse_click(center(restart))
	await layout()
	var fresh := current_scene
	check(is_instance_valid(fresh) and fresh != world and fresh.sea_conditions == &"live" and FIELD.severity == 0.55,
		"a real return to the beach starts again with Serie viva")
	# The old scene is gone, but AudioServer releases queued Ogg playbacks asynchronously.
	# Wait for observable release, not a fixed number of frames or a blind sleep.
	var deadline := Time.get_ticks_msec() + 1500
	while not playbacks_released(old_playbacks) and Time.get_ticks_msec() < deadline:
		await process_frame
	check(playbacks_released(old_playbacks), "AudioServer releases old scene playbacks after reload")
	quit_with_result()

func playback_refs(sound: Node) -> Array[WeakRef]:
	var result: Array[WeakRef] = []
	for child in sound.get_children():
		var player := child as AudioStreamPlayer
		if player and player.has_stream_playback():
			result.append(weakref(player.get_stream_playback()))
	return result

func playbacks_released(playbacks: Array[WeakRef]) -> bool:
	for playback in playbacks:
		if playback.get_ref() != null:
			return false
	return true

func quit_with_result() -> void:
	paused = false
	for issue in failures:
		printerr("FAIL: ", issue)
	print("sea pause menu: %d checks; %s" % [checks, "PASS" if failures.is_empty() else "FAIL"])
	quit(0 if failures.is_empty() else 1)

func layout() -> void:
	await process_frame
	await process_frame

func center(control: Control) -> Vector2:
	return control.get_global_transform_with_canvas() * (control.size * .5)

func touch(point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = point
	event.pressed = down
	root.push_input(event, true)

func tap(point: Vector2) -> void:
	touch(point,true)
	touch(point,false)

func mouse_click(point: Vector2) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event,true)

func key_tap(key: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.pressed = down
		root.push_input(event,true)
