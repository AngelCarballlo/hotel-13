extends SceneTree
## Public launch, continuous water entry and beach return, without a score or timer.
const WORLD := preload("res://main.tscn")
var failures: PackedStringArray = []

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, detail: String) -> void:
	if not condition: failures.append(detail)

func touch(point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 1
	event.position = point
	event.pressed = down
	root.push_input(event,true)

func drag(point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 1
	event.position = point
	root.push_input(event,true)

func tap(button: Button) -> void:
	var point := button.get_global_transform_with_canvas() * (button.size * 0.5)
	touch(point,true)
	touch(point,false)

func run() -> void:
	root.size = Vector2i(1050,600)
	var world = WORLD.instantiate()
	root.add_child(world)
	current_scene = world
	world.set_physics_process(false)
	var old_id: int = world.get_instance_id()
	var rider = world.rider
	rider.haptics_enabled = false
	world.sound.set_muted(true)
	await process_frame
	check(rider.state == &"walk" and rider.position.z > 3.0 and absf(rider.velocity.length()) < 0.01, "fresh launch stands still on the beach")
	check(rider.position.y >= world.water_v2.sample_height(rider.position.x,rider.position.z,world.sim_time), "spawn above the water")
	check(world.pause_menu.find_child("Mode",true,false) == null, "no arcade mode selection")
	check(world.pause_menu.find_child("Stats",true,false) == null, "no records or score label")
	var restart: Button = world.pause_menu.find_child("Restart",true,false)
	check(restart.text == "Volver a la playa", "restart is a beach return")
	if not failures.is_empty():
		finish()
		return
	var dt := 1.0 / Engine.physics_ticks_per_second
	var start: float = world.sim_time
	var origin := root.get_visible_rect().size * 0.55
	var target := origin + Vector2.UP * 160.0
	var spawn: Vector3 = rider.position
	var max_spawn_depth := 0.0
	var entered := false
	var met_face := false
	var accepted := true
	for frame in range(ceili(65.0/dt)):
		if frame == 0:
			touch(origin,true)
			drag(target)
		if not entered and rider.state == &"swim":
			entered = true
		if not met_face and entered and rider.state == &"surf" and world.sim_time-start <= 7.0:
			var sea = world.water_v2.coastal
			var p:Vector3 = rider.position
			var crest:float = sea.plunge.local_crest(p.x,p.z,world.sim_time).x
			if absf(crest-p.z)<9.0 and sea.surface_at(p.x,crest)-sea.surface_at(p.x,crest+17.0)>7.0 and sea.surface_at(p.x,p.z)>2.0:
				met_face = true
				touch(target,false)
		if frame == ceili(7.0/dt) and not met_face: touch(target,false)
		if not world.step_simulation(dt,true):
			accepted = false
			break
		if frame % Engine.physics_ticks_per_second == 0:
			max_spawn_depth = maxf(max_spawn_depth,world.water_v2.coastal.face_at(spawn.x,spawn.z).z)
		if frame % 120 == 0: await process_frame
	check(entered, "walking into the sea transitions to paddling")
	check(met_face, "one held touch from the dry beach reaches a normal-set face in seven seconds")
	check(max_spawn_depth < 0.01, "the unattended spawn remains dry as normal and giant sets pass")
	check(accepted and world.sim_time-start >= 64.9, "session continues past 60 seconds")
	check(rider.begin_pointer(5,origin,root.get_visible_rect().size), "controls still accept input after former time limit")
	rider.cancel_input()
	tap(world.pause_menu.pause_button)
	await process_frame
	check(paused, "pause remains available")
	tap(restart)
	await process_frame
	await process_frame
	var next = current_scene
	check(not paused and is_instance_valid(next) and next.get_instance_id() != old_id and next.rider.state == &"walk" and next.rider.position.z > 3.0, "pause return starts a new free beach session")
	if is_instance_valid(next):
		next.set_physics_process(false)
		next.sound.set_muted(true)
	finish()

func finish() -> void:
	if failures.is_empty(): print("PASS sandbox: dry beach, continuous paddling, unlimited play, no records, pause and beach return")
	else:
		for failure in failures: printerr("FAIL: ",failure)
	quit(0 if failures.is_empty() else 1)
