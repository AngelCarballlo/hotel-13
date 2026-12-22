extends SceneTree
# Real touch events; let the outside world move naturally. No prescribed turn
# time, wake-up call, input-to-state injection, or resets to place us inside a wave.
const World := preload("res://main.tscn")
func _initialize() -> void: call_deferred("_run")

func _touch(at:Vector2, down:bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at
	event.pressed = down
	root.push_input(event,true)

func _drag(at:Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.position = at
	root.push_input(event,true)

func _approach(turn_depth:float, spread:float, delay:float = 0.0) -> Dictionary:
	var w = World.instantiate()
	root.add_child(w)
	w.set_physics_process(false)
	w.sound.set_muted(true)
	var hz := Engine.physics_ticks_per_second
	var dt := 1.0/hz
	var point := root.get_visible_rect().size * 0.5
	var short_px := minf(point.x,point.y)*2.0
	var last := point
	var turned := false
	var caught := -1.0
	var clock := 0.0
	var trim := 0.0
	var farthest := 0.0
	var held := false
	var fell := false
	for i in 18*hz:
		clock += dt
		if clock >= delay and not held:
			_touch(point,true); held = true
			last = point + Vector2.UP.rotated(-0.15) * short_px * 0.19
			_drag(last)
		if held and not turned and w.rider.position.z < -turn_depth:
			last = point + Vector2(1,0.12).normalized()*short_px*spread
			_drag(last); turned = true
		if not w.step_simulation(dt): break
		farthest = maxf(farthest,-w.rider.position.z)
		if w.rider.state == &"surf":
			if caught < 0: caught = clock
			trim += dt
		if w.rider.state == &"wipeout":
			fell = true
			break
	if held: _touch(last,false)
	var stats := {"turn_depth":turn_depth,"travel_frac":spread,"delay":delay,"catch_s":snappedf(caught,.01),"surf_s":snappedf(trim,.01),"offshore_m":snappedf(farthest,.1),"fall":fell}
	w.free()
	return stats

# Third-party initial conditions for the body's finite-stroke test only: the
# moving/wetted board is constrained by the normal four-probe solver throughout.
func _pump_speed(incline:float, release:bool) -> Dictionary:
	var pond := preload("res://tests/surf_physical_water.gd").Pond.new()
	pond.face = incline
	var r := preload("res://rider/surf_controller.gd").new()
	root.add_child(r)
	r.set_wave_field(pond)
	r.enable_physical_water(pond.layers)
	r.place_on_board(Vector3(0,0,-30),Vector3.RIGHT,8.0,0.0)
	var dt := 1.0/60
	var finger := Vector2(220,280)
	_touch(finger,true)
	for k in range(1,77):
		if release and k == 53: _touch(finger,false)
		r.advance(dt,k*dt)
	if not release: _touch(finger,false)
	var stats := {"nose_speed":r.velocity.x,"jump":not r.last_takeoff.is_empty(),"state":r.state}
	r.free()
	return stats

func _remount() -> Dictionary:
	var w = World.instantiate()
	root.add_child(w)
	w.set_physics_process(false)
	w.sound.set_muted(true)
	var hz := Engine.physics_ticks_per_second
	var dt := 1.0/hz
	var p := root.get_visible_rect().size*0.5
	var span := minf(180,p.y*0.9)
	var t := 0.0
	var fell := -1.0
	var retry := false
	var recovery := -1.0
	var release := p
	var reason := ""
	_touch(p,true)
	_drag(p+Vector2(-0.18,-1).normalized()*span)
	for k in 18*hz:
		t += dt
		# Enter the lip on the warmed compact sea or the cold native set, as in plunge_replay.
		if fell < 0 and float(k + 1) / hz >= (8.94 if hz == 30 else 8.10):
			release = p+Vector2(1,1.1).normalized()*span
			_drag(release)
		elif fell >= 0 and not retry and t-fell > 0.22:
			_touch(p,true)
			release = p+Vector2.RIGHT*span
			_drag(release)
			retry = true
		if not w.step_simulation(dt): break
		if fell < 0 and w.rider.state == &"wipeout":
			fell = t
			reason = w.rider.last_landing.reason
			_touch(release,false)
		elif fell >= 0 and w.rider.state == &"surf":
			recovery = t-fell
			break
	_touch(release,false)
	var stats := {"fall_s":fell,"cause":reason,"retry_s":recovery,"jump":not w.rider.last_takeoff.is_empty()}
	w.free()
	return stats

# Controlled shallow shelf: the same drag is held while a finite liquid
# sheet crosses the standing rider. No immunity once actually on the board.
func _standing_window() -> bool:
	var water := preload("res://tests/surf_physical_water.gd").Pond.new()
	water.level = 0.1
	var r := preload("res://rider/surf_controller.gd").new()
	root.add_child(r)
	r.set_wave_field(water)
	r.enable_physical_water(water.layers)
	r.return_to_beach(Vector3(0,0,-6.0))
	var dt := 1.0/60
	for k in range(1,6): r.advance(dt,k*dt)
	r.set_camera_heading(Vector3.RIGHT)
	_touch(Vector2(120,250),true)
	_drag(Vector2(120,140))
	water.roof = true
	var states: PackedStringArray = []
	r.state_changed.connect(func(_before:StringName,after:StringName): states.append(String(after)))
	for k in range(6,76): r.advance(dt,k*dt)
	var moving_prone := r.state == &"swim" and r.velocity.x > 2.5
	water.roof = false
	for k in range(76,96): r.advance(dt,k*dt)
	var ok := moving_prone and states == PackedStringArray(["surf"])
	print("POP-UP CLEARANCE: still paddles with a sheet across chest ",moving_prone,", subsequent states ",states)
	_touch(Vector2(120,140),false)
	r.free()
	return ok

func _run() -> void:
	var ok := _standing_window()
	# Lower analog reach on a narrow phone, varying approach distance and an
	# optional late start. Include a straight, full-speed paddle as a negative.
	if "--compact" in OS.get_cmdline_user_args():
		for case in [[12.0,0.063,0.0],[15.0,0.075,0.75],[18.0,0.08,0.0],[12.0,0.10,1.3],[13.0,0.16,0.0],[100.0,0.08,0]]:
			var run := _approach(case[0],case[1],case[2])
			print("THUMB ",run)
			if case[0] < 100: ok = ok and run.surf_s > 4 and not run.fall
			else: ok = ok and run.catch_s < 0 and run.offshore_m > 24
	var late := _remount()
	print("REMOUNT ",late)
	ok = ok and late.fall_s > 0 and late.retry_s > 0.6 and late.retry_s < 1.35 and not late.jump
	for face:float in [0.0,0.38]:
		var coast := _pump_speed(face,false)
		var pump := _pump_speed(face,true)
		var gain:float = pump.nose_speed-coast.nose_speed
		print("EXTEND incline ",face," coast ",coast," pump ",pump," gain ",gain)
		ok = ok and not pump.jump and pump.state == &"surf" and (absf(gain)<0.001 if face==0.0 else gain > 0.06 and gain < 1.0)
	await process_frame
	await process_frame
	quit(0 if ok else 1)
