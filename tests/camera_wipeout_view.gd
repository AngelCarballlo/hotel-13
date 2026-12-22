extends SceneTree
# Touch-only wipeout and remount on each physical sea. The camera may not cut through either transition.
# Run natively or add "-- --compact" to exercise the mobile/Web water profile.
const World := preload("res://main.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var w = World.instantiate()
	root.add_child(w)
	w.set_physics_process(false)
	w.sound.set_muted(true) # Input still arms sound; do not start playback in the camera-only test.
	var hz := Engine.physics_ticks_per_second
	var dt := 1.0 / hz
	# Compact: pre-warmed swell catches the rider with its lip.
	# Native: catch the cold shoulder, charge an actual jump and cross the landing.
	var turn := 8.94 if hz == 30 else 7.82
	var expected_causes := ["lip"] if hz == 30 else ["landing","pearling"]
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
	var fell_at := -1.0
	var remount_at := -1.0
	var completed := true
	# Late turns can meet the lip at different times after changing the coastal
	# geometry. Observe the actual impact and measure recovery from that tick.
	for k in range(1, 18 * hz + 1):
		var direction := Vector2(-0.18,-1) if k * dt < turn else Vector2(1,1.1 if hz==30 else 0.1)
		var charging := false
		if hz!=30:
			var hold_tick := roundi(10.8 * hz)
			var release_tick := roundi((10.8 + 0.78) * hz)
			charging = k>=hold_tick and k<release_tick
			if k == hold_tick or k == release_tick:
				touch.position = finger if k==hold_tick else finger + Vector2(-1,1).normalized()*minf(180,finger.y*0.9)
				touch.pressed = false
				root.push_input(touch,true)
				touch.position = finger
				touch.pressed = true
				root.push_input(touch,true)
			if k>=release_tick: direction=Vector2(-1,0.5)
		var drag := InputEventScreenDrag.new()
		drag.position = finger + direction.normalized() * minf(180, finger.y * 0.9)
		if not charging: root.push_input(drag, true)
		if not w.step_simulation(dt):
			completed = false
			break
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
		if fell_at < 0 and w.rider.state == &"wipeout" and w.rider.last_landing.get("reason") in expected_causes:
			fell_at = k * dt
		if remount_at < 0 and fell_at >= 0 and w.rider.state == &"surf":
			remount_at = k * dt
		if remount_at >= 0 and k * dt >= remount_at + 0.45: break
	var elapsed := remount_at - fell_at
	print("Camera late turn: impact=",fell_at,", seconds to remount=",elapsed,", boom m/s=",peak_speed,
		", view deg/s=",peak_turn,", portrait framing misses=",outside)
	var passed := completed and fell_at >= 0 and absf(elapsed - 1.5) <= dt and peak_speed <= 18.5 and peak_turn < 300.0 and outside == 0
	touch.pressed = false
	root.push_input(touch, true)
	w.queue_free()
	await process_frame
	await process_frame
	quit(0 if passed else 1)
