extends SceneTree
## Run with -- --compact. Exercise the actual compact scene and shader uniforms.
const Menu := preload("res://ui/pause_menu.gd")
const Surf := preload("res://prototype/surf_sandbox.tscn")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func run() -> void:
	for size_px in [Vector2(3440, 960), Vector2(960, 3440)]:
		var scale := Menu.compact_3d_scale(size_px, 1.0)
		check(is_equal_approx(size_px.x * size_px.y * scale * scale, 1152.0 * 480.0),
			"Wide and tall compact views must obey the same 3D pixel budget.")
	var previous := physics_interpolation
	var world = Surf.instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	check(world.pause_menu.adaptive.compact and physics_interpolation, "Compact must drive both rendering profiles.")
	check(Engine.physics_ticks_per_second == 30, "The simulation must remain at 30 Hz.")
	var rider = world.rider
	check(rider.is_physics_interpolated_and_enabled() and world.chase.is_physics_interpolated_and_enabled(),
		"Both board and camera transforms must participate in presentation interpolation.")
	rider.begin_pointer(1, Vector2(400, 250), Vector2(800, 500))
	rider.drag_pointer(1, Vector2(450, 160))
	var from: Vector3 = rider.position
	var t0: float = world.sim_time
	world.step_simulation(1.0 / 30.0)
	var to: Vector3 = rider.position
	var t1: float = world.sim_time
	check(from.distance_to(to) > 0.0001, "The test input must actually move the rider.")
	var material: ShaderMaterial = world.sea.get_node("Sea").material_override
	for frame in 4:
		await process_frame
		world._process(0.0)
		var weight := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
		var expected := from.lerp(to, weight)
		check(is_equal_approx(material.get_shader_parameter("sea_time"), lerpf(t0, t1, weight)),
			"The painted wave must use the same subframe as the board.")
		check(Vector2(expected.x, expected.z).is_equal_approx(material.get_shader_parameter("focus")),
			"Spray and surface focus must follow the presented board.")
		check(is_equal_approx(world.sim_time, t1) and to == rider.position,
			"An extra draw frame must not advance the rider or simulation clock.")
	world.free()
	check(physics_interpolation == previous, "Exiting the compact scene must restore interpolation.")
	if not failed:
		print("PASS: bounded compact raster; 30 Hz sim with synchronized subframe presentation")
	quit(1 if failed else 0)
