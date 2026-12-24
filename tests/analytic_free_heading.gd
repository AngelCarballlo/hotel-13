extends SceneTree
## Free-surf regression: test the lens the player sees, not only the steering yaw.
const CameraRig := preload("res://prototype/reef_chase.gd")
const DIRECTIONS := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT]
var failures := PackedStringArray()

func _initialize() -> void:
	run.call_deferred()

func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z).normalized()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)

func camera_circle(hz: int) -> void:
	var dt := 1.0 / hz
	var cam := CameraRig.new()
	root.add_child(cam)
	for state: StringName in [&"walk", &"swim", &"surf", &"air"]:
		var p := Vector3.ZERO
		cam.reset_chase(p, Vector3.FORWARD, state)
		var max_step := 0.0
		for heading: Vector3 in DIRECTIONS:
			for i in 4 * hz:
				var previous := flat(-cam.global_basis.z)
				var velocity := heading * 8.0
				p += velocity * dt
				cam.set_rider_anchor(p + Vector3.UP)
				cam.advance(dt, p, velocity, state, heading)
				max_step = maxf(max_step, previous.angle_to(flat(-cam.global_basis.z)))
			var view := flat(-cam.global_basis.z)
			check(view.dot(heading) > 0.85, "%s cannot face %s (%d Hz)" % [state, heading, hz])
			check(view.dot(flat(cam.steering_heading())) > 0.98,
					"%s lens and new gesture disagree (%d Hz)" % [state, hz])
		check(max_step < deg_to_rad(15), "%s snaps during an ordinary turn (%d Hz)" % [state, hz])
	cam.free()

func touch(point: Vector2, pressed: bool, cancelled := false, id := 1) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = pressed
	event.canceled = cancelled
	root.push_input(event, true)

func drag(point: Vector2, id := 1, relative := Vector2.ZERO) -> void:
	var event := InputEventScreenDrag.new()
	event.relative = relative
	event.index = id
	event.position = point
	root.push_input(event, true)

func walk_toward_shore(world: Node, hz: int) -> void:
	var dt := 1.0 / hz
	var centre := root.get_visible_rect().size * 0.5
	var start: Vector3 = world.rider.position
	var time_start: float = world.sim_time
	# A held backward drag walks inland (+Z) even as the lens turns around.
	touch(centre, true)
	var landward := centre + Vector2.DOWN * 100.0
	for tick in 5 * hz:
		drag(landward)
		world.step_simulation(dt)
	check(world.rider.state == &"walk" and world.rider.position.z > start.z + 15.0,
			"turning the camera bent a held drag back toward the water")
	var view := flat(-world.chase.global_basis.z)
	check(view.dot(Vector3.BACK) > 0.85, "the actual game cannot look back toward the beach")
	# A new forward drag must continue in the direction the screen now shows.
	touch(landward, false, true)
	var turn_at: Vector3 = world.rider.position
	touch(centre, true)
	var onward := centre + Vector2.UP * 100.0
	for tick in hz:
		drag(onward)
		world.step_simulation(dt)
	touch(onward, false, true)
	var delta: Vector3 = world.rider.position - turn_at
	check(delta.dot(view) > 3.0, "fresh forward drag and visible camera disagree after reversing")
	for tick in hz:
		world.step_simulation(dt)
	check(world.rider.velocity.length() < 0.1 and world.rider.state == &"walk",
			"cancelled touch still steers the board")
	check(absf(world.sim_time - time_start - 7.0) < 0.001, "input changed the simulation clock")

func look_while_steering(world: Node, hz: int) -> void:
	var size := root.get_visible_rect().size
	var start := size * Vector2(0.35, 0.60)
	var other := size * Vector2(0.40, 0.40)
	var turn := Vector2.RIGHT * (0.50 * minf(size.x, size.y))
	var view := flat(-world.chase.global_basis.z)
	var origin: Vector3 = world.rider.position
	touch(start, true)
	drag(start + Vector2.UP * 100.0)
	touch(other, true, false, 2)
	drag(other + turn, 2, turn)
	for tick in 2 * hz:
		world.step_simulation(1.0 / hz)
	check(flat(-world.chase.global_basis.z).dot(view) < -0.85,
			"second finger cannot look behind while the first one steers")
	check((world.rider.position - origin).dot(view) > 8.0,
			"orbiting pulled the rider away from a held heading")
	touch(other + turn, false, true, 2)
	touch(start + Vector2.UP * 100.0, false)

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		printerr("Cannot open the public launcher")
		quit(1)
		return
	for frame in 8:
		await process_frame
		if current_scene and current_scene.scene_file_path == "res://prototype/surf_sandbox.tscn":
			break
	if not current_scene or current_scene.scene_file_path != "res://prototype/surf_sandbox.tscn":
		printerr("Expected the analytic sandbox")
		quit(1)
		return
	var world = current_scene
	world.set_physics_process(false)
	world.sound.set_muted(true)
	camera_circle(Engine.physics_ticks_per_second)
	walk_toward_shore(world, Engine.physics_ticks_per_second)
	look_while_steering(world, Engine.physics_ticks_per_second)
	unload_current_scene()
	await process_frame
	for label in failures:
		printerr("FAIL: ", label)
	if failures.is_empty():
		print("Free heading: full orbit, shoreward regrip and touch cancellation OK at ", Engine.physics_ticks_per_second, " Hz")
	quit(0 if failures.is_empty() else 1)
