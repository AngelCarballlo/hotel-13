extends SceneTree
## Compares actual world snapshots, not two colour presets. Run via --headless -s.
const STAGE := preload("res://main.tscn")
const FIELD := preload("res://ocean/wave_field.gd")
const STEP := 1.0 / 60.0

var failures: PackedStringArray = []
var checks := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)

func run() -> void:
	var world: Node3D = STAGE.instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	check(world.has_method("set_sea_conditions") and world.has_method("can_change_sea_conditions"),
		"Sea-condition transition contract is missing from the actual stage")
	if not failures.is_empty():
		await finish(world)
		return
	check(world.sea_conditions == &"live" and FIELD.severity == 0.55 and FIELD.session_phase == 0.0,
		"The default still needs to be the unaltered live series")
	for i in 139:
		world._physics_process(STEP)
	var t: float = world.sim_time
	var old_camera: Transform3D = world.chase.global_transform
	var old_rider: Transform3D = world.rider.global_transform
	var old_velocity: Vector3 = world.rider.velocity
	var live_heightmap: PackedByteArray = world.ocean._height_image.get_data()
	var live_roof: PackedByteArray = world.ocean._roof_image.get_data()
	var live_stats := field_stats()
	var old_mesh_peak := drawn_crest(world.breaker)
	check(not world.can_change_sea_conditions() and not world.set_sea_conditions(&"calm"),
		"Cannot mutate the shore break without opening pause")
	world.pause_menu.set_paused(true)
	check(world.can_change_sea_conditions(), "Paused dry starter beach must allow conditions")
	check(not world.set_sea_conditions(&"unknown") and world.sea_conditions == &"live",
		"Unknown condition must be rejected without modifying the current one")
	check(world.set_sea_conditions(&"calm") and world.sea_conditions == &"calm", "Calmer sea not enabled")
	check(world.sim_time == t and world.rider.global_transform == old_rider and world.rider.velocity == old_velocity
		and world.rider.state == &"walk" and world.chase.global_transform == old_camera and paused,
		"Changing sea conditions must not move/reorient the rider or camera or advance/unpause the simulation")
	var calm_stats := field_stats()
	check(live_stats.x-calm_stats.x > 1.0 and calm_stats.x > 1.9, "Calm must have a visibly smaller but real crest")
	check(live_stats.y-calm_stats.y > 1.4 and calm_stats.y > 2.4, "Difference in the vertical face must be physical")
	check(live_stats.z-calm_stats.z > 0.18 and calm_stats.z > 1.5, "Calmer swell travels shoreward at a different speed")
	check(world.ocean._height_image.get_data() != live_heightmap and world.ocean._roof_image.get_data() != live_roof,
		"Paused ocean and roof texture still show the old physics")
	check(old_mesh_peak-drawn_crest(world.breaker) > 0.65, "Paused world still draws the previous huge curl")
	check_frame_textures(world, t)
	var open_side := FIELD.tube_lane(37.0,0.0)
	var lane := FIELD.tube_lane(0.0,0.0)
	check(FIELD.tube_clearance(open_side.x,open_side.z,0.0) == 0.0
		and FIELD.tube_clearance(lane.x,lane.z+7.0,0.0) == 0.0,
		"Calmer sea must provide both the open shoulder and the shoreward exit")
	# Repeating a selected preset cannot trigger a second render reset or alter the frame.
	var calm_heightmap: PackedByteArray = world.ocean._height_image.get_data()
	check(world.set_sea_conditions(&"calm") and world.ocean._height_image.get_data() == calm_heightmap, "Already selected must be stable")
	# Test-only placement in water: verify an unsafe request has *no* side effects,
	# not just that can_change_sea_conditions() returns a disabled control.
	world.rider.place_on_board(FIELD.tube_lane(FIELD.pocket_x_near(0.0,t),t), Vector3.RIGHT, 5.0,t)
	world._apply_world(0.0)
	var wet_rider: Transform3D = world.rider.global_transform
	var wet_velocity: Vector3 = world.rider.velocity
	var wet_map: PackedByteArray = world.ocean._height_image.get_data()
	check(not world.can_change_sea_conditions() and not world.set_sea_conditions(&"live") and world.sea_conditions == &"calm"
		and world.rider.global_transform == wet_rider and world.rider.velocity == wet_velocity and world.sim_time == t
		and world.ocean._height_image.get_data() == wet_map and FIELD.severity < 0.55,
		"Switch attempted while afloat must reject atomically, without changing the table, snapshots, or field")
	world.rider.return_to_beach(old_rider.origin)
	world.chase.reset_chase(old_rider.origin, Vector3.FORWARD, &"walk")
	world._apply_world(0.0)
	check(world.set_sea_conditions(&"live") and field_stats() == live_stats and FIELD.severity == 0.55,
		"Going back to live must give the exact original wave and phase")
	check(world.ocean._height_image.get_data() == live_heightmap and world.ocean._roof_image.get_data() == live_roof,
		"A/B/A must recover the exact original current and following snapshots")
	print("live crest/face/speed %s; calm %s" % [live_stats, calm_stats])
	await finish(world)

func field_stats() -> Vector3:
	var crest := FIELD.crest_z(0.0,0.0)
	var h := FIELD.sample_height(0.0,crest,0.0)
	return Vector3(h,h-FIELD.sample_height(0.0,crest+6.5,0.0),FIELD.crest_z(0.0,1.0)-crest)

func drawn_crest(breaker: Node3D) -> float:
	var pocket: MeshInstance3D = breaker.get_node("PeelingPocket")
	var buffer := pocket.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = buffer[Mesh.ARRAY_VERTEX]
	var peak := -INF
	for vertex in vertices:
		peak=maxf(peak,vertex.y)
	return peak

func check_frame_textures(world: Node3D, t: float) -> void:
	var ocean = world.ocean
	var nx: int = ocean._xs.size()
	var f0: float = floorf(t*10.0)/10.0
	var f1 := f0+0.1
	var fit := 0.0
	var roof_fit := 0.0
	for ix in range(nx/2-5, nx/2+6):
		var x: float = ocean._anchor.x + ocean._xs[ix]
		for iz in range(25,55):
			var z: float = minf(ocean._anchor.y+ocean._zs[iz],9.0)
			var pixel: Color = ocean._height_image.get_pixel(ix,iz)
			fit=maxf(fit,absf(pixel.r-FIELD.sample_height(x,z,f0)))
			fit=maxf(fit,absf(pixel.g-FIELD.sample_height(x,z,f1)))
		roof_fit=maxf(roof_fit,absf(ocean._roof_image.get_pixel(ix,0).r-FIELD.crest_z(x,f0)))
		roof_fit=maxf(roof_fit,absf(ocean._roof_image.get_pixel(ix,1).r-FIELD.crest_z(x,f1)))
	check(fit < 0.00005 and roof_fit < 0.00005, "Reanchored two water/roof snapshot times must match physics immediately")

func finish(world: Node3D) -> void:
	paused=false
	world.queue_free()
	await process_frame
	await process_frame
	for problem in failures:
		printerr("FAIL: ",problem)
	print("sea conditions: %d checks; %s" % [checks, "PASS" if failures.is_empty() else "FAIL"])
	quit(0 if failures.is_empty() else 1)
