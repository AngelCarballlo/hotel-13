extends SceneTree
# Same compact beach, same first drag: a shoulder turn asks for a pop-up,
# holding out to sea does not. No transforms, state overrides or respawns.
const WORLD := preload("res://main.tscn")
const BOARD := preload("res://rider/surf_controller.gd")
const PHYSICAL_TEST := preload("res://tests/surf_physical_water.gd")

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var out := _ride(false)
	var turn := _ride(true)
	print("paddle out: ",out,"; shoulder turn: ",turn)
	var clear := _prone_velocity(false)
	var hit := _prone_velocity(true)
	print("prone clear vs jet velocity: ",clear," / ",hit)
	var ok: bool = clear.is_finite() and hit.is_finite() and hit.z > clear.z + 1 and hit.x > clear.x + 0.3
	ok = ok and out.farthest_z < -24.0 and out.caught < 0 and not out.fell
	ok = ok and turn.caught >= 8.0 and turn.surf_time > 3.0 and not turn.fell
	await process_frame
	await process_frame
	quit(0 if ok else 1)

func _ride(turn: bool) -> Dictionary:
	var world = WORLD.instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	var origin := root.get_visible_rect().size * 0.5
	var touch := InputEventScreenTouch.new()
	touch.index = 0; touch.position = origin; touch.pressed = true
	root.push_input(touch, true)
	var hz := Engine.physics_ticks_per_second
	var turn_time := 8.42 if hz == 30 else 8.14
	var stats := {"farthest_z": 0.0, "caught": -1.0, "surf_time": 0.0, "fell": false}
	var consecutive := 0.0
	for tick in range(1, 15 * hz + 1):
		var t := float(tick) / hz
		var dir := Vector2(-0.18,-1)
		if turn and t >= turn_time: dir = Vector2(1,0.1)
		if turn and t > 12.4: dir = Vector2(1,-0.28)
		if turn and t > 13.25: dir = Vector2(1,0.55)
		var drag := InputEventScreenDrag.new()
		drag.index = 0; drag.position = origin + dir.normalized() * minf(180, origin.y * 0.9)
		root.push_input(drag, true)
		if not world.step_simulation(1.0 / hz): stats.fell = true; break
		var r = world.rider
		stats.farthest_z = minf(stats.farthest_z,r.position.z)
		if r.state == &"surf":
			if stats.caught < 0: stats.caught = t
			consecutive += 1.0 / hz
			stats.surf_time = maxf(stats.surf_time,consecutive)
		else: consecutive = 0.0
		if r.state == &"wipeout": stats.fell = true
	touch.pressed = false; root.push_input(touch,true)
	world.free()
	return stats

# Same paddle in a controlled pool. The finite jet crosses the prone torso
# for a fifth of a second; nothing in this fixture moves or resets the rider.
func _prone_velocity(with_jet: bool) -> Vector3:
	var water := PHYSICAL_TEST.Pond.new()
	water.level = 0.54
	water.jet = Vector3(3,-1,6)
	var r := BOARD.new()
	root.add_child(r)
	r.set_wave_field(water)
	r.enable_physical_water(water.layers)
	r.begin_pointer(1,Vector2(200,200),Vector2(800,600))
	r.drag_pointer(1,Vector2(200,60))
	for i in 132:
		water.roof = with_jet and i >= 120
		r.advance(1.0/60,(i+1)/60.0)
	var result := r.velocity if r.state == &"swim" else Vector3.INF
	r.free()
	return result
