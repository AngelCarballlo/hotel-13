extends SceneTree
# A crumbling wave and a chosen aerial must both load the hull on re-entry.
# Exercise default handling at both shipping rates, with mirrored trajectories.
const Rider := preload("res://rider/surf_controller.gd")
const Sea := preload("res://tests/surf_jump_landing.gd").Sea

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "beach-left" in args or "beach-right" in args:
		_beach(-1 if "beach-left" in args else 1)
		return
	var ok := true
	for hz: int in [30, 60]:
		for side: int in [-1, 1]:
			var sea := Sea.new()
			var r := Rider.new()
			root.add_child(r)
			r.easy_handling = true
			r.set_wave_field(sea)
			r.enable_physical_water(sea.layers)
			r.set_ground_height(func(_x: float, _z: float) -> float: return -25.0)
			r.place_on_board(Vector3(0, 0, -100), Vector3.RIGHT * side, 8.0, 0.0)
			r.position.y += 2.5 # Ballistic drop from a crest, with no ollie.
			var impacts: Array[float] = []
			r.water_entry.connect(func(_p, _v, impulse, _flight): impacts.append(impulse))
			var depth := 0.0
			for i in 2 * hz:
				var t := (i + 1.0) / hz
				r.advance(1.0 / hz, t)
				depth = maxf(depth, sea.sample_height(r.position.x, r.position.z, t) - r.position.y)
			print("Crest drop %d Hz side %d: draft %.3f m, %d entries" % [hz, side, depth, impacts.size()])
			ok = ok and depth < 0.14 and impacts.size() == 1 and r.last_landing.get("clean", false)
			r.free()
			var last_turn := 0.0
			for lateral: float in [0.20, 0.35, 0.55, 0.95]:
				var direction := _steer(hz, side, lateral, false).x
				ok = ok and direction > last_turn + 5.0 and direction < 90.0
				last_turn = direction
			var crest := _steer(hz, side, 0.65, true)
			ok = ok and crest.y < 25.0 and crest.z >= 0.0 and crest.z < 10.0
			var aerial := _steer(hz, side, 0.35, false, true)
			ok = ok and aerial.y > 45.0 and aerial.z >= 0.0 and aerial.z < 15.0
	quit(0 if ok else 1)

# Play from the shipping beach using the same single-touch event path as mobile.
func _beach(side: int) -> void:
	var w = preload("res://main.tscn").instantiate()
	root.add_child(w)
	w.set_physics_process(false)
	w.sound.set_muted(true)
	var hz := Engine.physics_ticks_per_second
	var point := root.get_visible_rect().size * 0.5
	var touch := InputEventScreenTouch.new()
	touch.position = point
	touch.pressed = true
	root.push_input(touch, true)
	var drag := InputEventScreenDrag.new()
	drag.position = point + Vector2(0.18 * side, -1.0).normalized() * minf(180, point.y * 0.9)
	root.push_input(drag, true)
	var frames := 0
	var depth := 0.0
	var accepted := true
	for i in 8 * hz:
		if not w.step_simulation(1.0 / hz):
			accepted = false
			break
		if w.rider.state == &"surf":
			var p: Vector3 = w.rider.position
			depth = maxf(depth, w.water_v2.sample_height(p.x, p.z, w.sim_time) - p.y)
			frames += 1
	print("Beach %d Hz side %d: %d riding frames, max draft %.3f m" % [hz, side, frames, depth])
	w.free()
	quit(0 if accepted and frames >= hz and depth < 0.30 else 1)

# Same one-finger input on a planar face makes turn gain and accidental aerial
# spins measurable independently of wave phase, at both shipping tick rates.
func _steer(hz: int, side: int, lateral: float, drop: bool, ollie := false) -> Vector3:
	var sea := Sea.new()
	sea.energy = 0.0
	var r := Rider.new()
	root.add_child(r)
	r.easy_handling = true
	r.set_wave_field(sea)
	r.enable_physical_water(sea.layers)
	r.set_ground_height(func(_x: float, _z: float) -> float: return -25.0)
	r.place_on_board(Vector3(0, 0, -80), Vector3.FORWARD, 8.0, 0.0)
	if drop: r.position.y += 2.5
	if ollie:
		for tick in 15: r.advance(1.0 / hz, (tick - 15.0) / hz)
		r.ollie(1.0)
	var touch := InputEventScreenTouch.new()
	touch.position = root.get_visible_rect().size * 0.5
	touch.pressed = true
	root.push_input(touch, true)
	var drag := InputEventScreenDrag.new()
	drag.position = touch.position + Vector2(side * lateral, -sqrt(1.0 - lateral * lateral)) * 100.0
	root.push_input(drag, true)
	var previous := r.heading
	var max_air_slip := 0.0
	var landing_turn := -1.0
	for i in (3 * hz if ollie else hz):
		var old_state := r.state
		r.advance(1.0 / hz, (i + 1.0) / hz)
		var course := Vector3(r.velocity.x, 0.0, r.velocity.z)
		if r.state == &"air":
			max_air_slip = maxf(max_air_slip, rad_to_deg(course.angle_to(r.heading)))
		elif old_state == &"air" and r.state == &"surf":
			landing_turn = rad_to_deg(previous.angle_to(r.heading))
		previous = r.heading
	var course_angle := rad_to_deg(atan2(r.velocity.x, -r.velocity.z)) * side
	touch.pressed = false
	root.push_input(touch, true)
	r.free()
	return Vector3(course_angle, max_air_slip, landing_turn)
