extends SceneTree
# The late turn hits the lip. A splash may hide the rider; the camera must not cut.
# Run: godot --headless -s tests/camera_wipeout_view.gd -- --compact
const World := preload("res://main.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var w = World.instantiate()
	root.add_child(w)
	w.set_physics_process(false)
	var hz := Engine.physics_ticks_per_second
	var dt := 1.0 / hz
	var finger := root.get_visible_rect().size * 0.5
	var touch := InputEventScreenTouch.new()
	touch.position = finger
	touch.pressed = true
	root.push_input(touch, true)
	var previous_offset := Vector3.ZERO
	var previous_view := Vector3.ZERO
	var peak_speed := 0.0
	var peak_turn := 0.0
	var outside := 0
	var fell := false
	var recovered := false
	for k in range(1, 15 * hz + 1):
		var direction := Vector2(-0.18,-1) if k * dt < 8.68 else Vector2(1,1.1)
		var drag := InputEventScreenDrag.new()
		drag.position = finger + direction.normalized() * minf(180, finger.y * 0.9)
		root.push_input(drag, true)
		w.step_simulation(dt)
		var cam: Camera3D = w.chase
		var body: Vector3 = w.surfer.camera_anchor_world()
		var offset := cam.global_position - body
		var view := -cam.global_basis.z
		if not previous_view.is_zero_approx():
			peak_speed = maxf(peak_speed, previous_offset.distance_to(offset) / dt)
			peak_turn = maxf(peak_turn, rad_to_deg(previous_view.angle_to(view)) / dt)
		previous_offset = offset
		previous_view = view
		# KEEP_HEIGHT: a 390:844 portrait is the narrower horizontal safe area.
		var chest := cam.to_local(body)
		var half_height := -chest.z * tan(deg_to_rad(cam.fov * 0.5))
		if absf(chest.y) > 0.9 * half_height or absf(chest.x) > 0.9 * half_height * 390.0 / 844.0:
			outside += 1
		fell = fell or w.rider.state == &"wipeout"
		recovered = recovered or (fell and w.rider.state == &"surf")
	print("Camera late turn: fall=",fell,", remount=",recovered,", boom m/s=",peak_speed,
		", view deg/s=",peak_turn,", portrait framing misses=",outside)
	var passed := fell and recovered and peak_speed <= 18.5 and peak_turn < 300.0 and outside == 0
	w.queue_free()
	await process_frame
	await process_frame
	quit(0 if passed else 1)
