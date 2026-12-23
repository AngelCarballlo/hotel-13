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
