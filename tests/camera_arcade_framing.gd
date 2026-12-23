extends SceneTree
# Fixed-clock open surf, an airborne turn, and the same scenario after the pause zoom changes.
const Chase := preload("res://presentation/chase_camera.gd")
var failures := PackedStringArray()

func _initialize() -> void:
	call_deferred("_run")

func height_at(p: Vector2) -> float:
	return 0.15 * sin(p.x * .2)

func _run() -> void:
	var cam := Chase.new()
	root.add_child(cam)
	if not cam.has_method("set_arcade_framing"):
		printerr("FAIL arcade framing has no activation")
		quit(1)
		return
	var position := Vector3(0, .3, -60)
	var velocity := Vector3(0, 0, -13)
	var legacy: Array = cam._composition(position, Vector3.FORWARD, velocity, &"surf", 13.)
	cam.call("set_arcade_framing", true)
	var arcade: Array = cam._composition(position, Vector3.FORWARD, velocity, &"surf", 13.)
	if (arcade[1] as Vector3).z >= (legacy[1] as Vector3).z - .8:
		failures.append("Fast surf doesn't reserve more space ahead")
	cam.set_shell_probe(func(_p:Vector3, _radius:float, _lead:float) -> bool: return false)
	cam.set_surface_height(height_at)
	cam.set_rider_anchor(position + Vector3.UP*.9)
	cam.reset_chase(position, Vector3.FORWARD, &"surf")
	var prior := -cam.global_basis.z
	var peak_turn := 0.
	var misses := 0
	var clearance := INF
	var zoomed := 0.
	for i in 300:
		var t := float(i) / 60.
		var turn := smoothstep(.7, 1.8, t)*2.1
		var direction := Vector3.FORWARD.rotated(Vector3.UP, turn)
		var jump_time := clampf(t-1., 0., 1.2)
		var flying := t > 1. and t < 2.2
		position += direction * (13. / 60.)
		position.y = height_at(Vector2(position.x,position.z)) + .3 + maxf(0., jump_time*(5.88-4.9*jump_time))
		velocity = direction * 13. + Vector3.UP * ((5.88-9.8*jump_time) if flying else 0.)
		if i == 150: cam.set_zoom_factor(2.)
		if i == 290: zoomed = cam.global_position.distance_to(position)
		cam.set_rider_anchor(position + Vector3.UP*.9)
		cam.advance(1./60., position, velocity, &"air" if flying else &"surf", direction)
		var eye := cam.global_position
		clearance = minf(clearance, eye.y-height_at(Vector2(eye.x,eye.z)))
		var view := -cam.global_basis.z
		peak_turn = maxf(peak_turn, rad_to_deg(prior.angle_to(view))*60.)
		prior = view
		for point: Vector3 in [position, position+Vector3.UP*1.64]:
			var local := cam.to_local(point)
			var vertical := -local.z*tan(deg_to_rad(cam.fov*.5))
			if local.z >= 0. or absf(local.y) > vertical*.91 or absf(local.x) > vertical*390./844.*.91:
				misses += 1
		if absf(cam.global_basis.x.y) > .0002: failures.append("Banked the horizon")
	print("Arcade eye clearance %.2fm, peak pan %.1f deg/s, portrait misses %d, 2x boom %.1fm" % [clearance, peak_turn, misses, zoomed])
	if clearance < .10 or misses or peak_turn > 170. or zoomed < 9.0:
		failures.append("Fast turn or landing clipped the frame, water, or lens")
	# A lip correction slides the rendered eye sideways. A thumb already
	# steering across this wave must keep the same reference axes.
	var input_before := cam.steering_heading()
	cam.global_position += Vector3(3.0, .8, -.4)
	cam.look_at(position + Vector3.UP, Vector3.UP)
	if input_before.length() < .9 or cam.steering_heading().distance_to(input_before) > .0001:
		failures.append("Occlusion correction changed the thumb steering frame")
	# A fresh arcade scene starts on board, so there is no one-frame carrying pose.
	var visual_script = load("res://presentation/surfer_visual.gd")
	var visual: Node3D = visual_script.new()
	root.add_child(visual)
	if not visual.has_method("set_arcade_pose"):
		failures.append("Arcade pose has no activation")
	else:
		visual.call("set_arcade_pose", true)
		visual.apply_pose(0., &"surf", Vector3.FORWARD*7.2, 0., Vector3.UP, 0.)
		var board := visual.get_node("Salitre") as Node3D
		if not board.position.is_zero_approx() or board.quaternion.angle_to(Quaternion.IDENTITY) > .001:
			failures.append("First frame still shows a carried board")
	for problem in failures: printerr("FAIL ", problem)
	visual.free()
	cam.free()
	quit(0 if failures.is_empty() else 1)
