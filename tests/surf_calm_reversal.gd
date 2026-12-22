extends SceneTree
# Same uninterrupted touch drag: brief opposite input still brakes, but
# holding it through the slowdown should let the rider turn without dismounting.
const Rider := preload("res://rider/surf_controller.gd")
const Sea := preload("res://tests/surf_jump_landing.gd").Sea
const HAND := Vector2(280, 260)
const VIEW := Vector2(800, 600)

class CrestBehindTrough:
	extends "res://tests/surf_jump_landing.gd".Sea
	func sample_height(x: float, z: float, t: float) -> float:
		return super.sample_height(x, z, t) + 1.5 * (1.0 - smoothstep(-38.0, -34.0, z))

func _initialize() -> void: call_deferred("_run")

func ride(hz: int, keep_holding: bool, profile: StringName, facing: Vector3, approaching := false) -> Dictionary:
	var sea: Sea = CrestBehindTrough.new() if approaching else Sea.new()
	sea.energy = 0.0
	var rider := Rider.new()
	rider.set_wave_field(sea)
	rider.enable_physical_water(sea.layers)
	rider.set_ground_height(func(_x: float, _z: float) -> float: return -20.0)
	root.add_child(rider)
	rider.set_board_profile(profile)
	rider.place_on_board(Vector3(0, 0, -30), facing, 5.0, 0.0)
	rider.set_camera_heading(facing)
	rider.begin_pointer(1, HAND, VIEW)
	rider.drag_pointer(1, HAND + Vector2.UP * 100)
	var m := {"approach": 0.0, "braked": 0.0, "turned_s": -1.0, "exit_v": 0.0, "upright": true, "jump": false}
	for i in 9 * hz:
		if i == 2 * hz:
			m.approach = rider.velocity.dot(facing)
			rider.drag_pointer(1, HAND + Vector2.DOWN * 100)
		if i == roundi(3.2 * hz): m.heading_at_slowdown = rider.heading.dot(facing)
		if i == 3 * hz:
			m.braked = rider.velocity.dot(facing)
			if not keep_holding: rider.end_pointer(1, HAND + Vector2.DOWN * 100)
		rider.advance(1.0 / hz, (i + 1.0) / hz)
		if i >= 2 * hz and rider.state != &"surf": m.upright = false
		if i > 2 * hz and m.turned_s < 0 and rider.velocity.dot(facing) < -2.0:
			m.turned_s = (i + 1.0) / hz - 2.0
	m.exit_v = rider.velocity.dot(facing)
	m.jump = not rider.last_takeoff.is_empty()
	rider.free()
	return m

func _run() -> void:
	var ok := true
	for hz: int in [30, 60]:
		var facing_crest := ride(hz, true, &"shortboard", Vector3.RIGHT, true)
		print("TROUGH_BEFORE_CREST ", hz, " ", facing_crest)
		ok = facing_crest.heading_at_slowdown > 0.99 and ok
		for profile: StringName in [&"shortboard", &"longboard", &"fish", &"gun"]:
			for facing: Vector3 in [Vector3.LEFT, Vector3.RIGHT]:
				for hold: bool in [true, false]:
					var m := ride(hz, hold, profile, facing)
					print("CALM_REVERSAL ", hz, " ", profile, " ", facing, " hold=", hold, " ", m)
					ok = m.approach > 4.0 and m.braked < m.approach * 0.8 and not m.jump and ok
					if hold:
						ok = m.upright and m.turned_s > 1.0 and m.turned_s < 5.0 and m.exit_v < -4.0 and ok
					else:
						ok = m.turned_s < 0.0 and m.exit_v > -0.5 and ok
	quit(0 if ok else 1)
