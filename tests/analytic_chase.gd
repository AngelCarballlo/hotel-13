extends SceneTree
## Exercise the camera independently of a particular set of moving waves.
const Rig := preload("res://prototype/reef_chase.gd")
var failures := PackedStringArray()
var crest := 0.
var roof_calls := 0
var fallback_calls := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok: failures.append(label)

func turn(hz: int) -> Vector3:
	var lens := Rig.new()
	root.add_child(lens)
	var p := Vector3.ZERO
	var dt := 1./hz
	lens.reset_chase(p,Vector3.FORWARD,&"surf")
	var worst := 0.
	for i in 2*hz:
		var dir := Vector3.FORWARD.rotated(Vector3.UP,(i+1)*1.5*dt)
		var prev := -lens.global_basis.z
		p += dir*14.*dt
		lens.set_rider_anchor(p+Vector3.UP)
		lens.advance(dt,p,dir*14.,&"surf",dir)
		worst = maxf(worst,prev.angle_to(-lens.global_basis.z))
	check(worst < .10 and absf(lens.global_basis.x.y)<.001, "turn jumped or rolled")
	check(lens.fov > 62., "speed anticipation did not widen the lens")
	var before := lens.global_position-p
	var dir := Vector3.FORWARD.rotated(Vector3.UP,3.)
	check(dir.angle_to(lens.steering_heading()) < .28, "too much lag through a carve")
	var initial_fov := lens.fov
	for i in hz:
		var v := dir*14.+Vector3.DOWN*4.
		p += v*dt
		lens.set_rider_anchor(p+Vector3.UP)
		lens.advance(dt,p,v,&"air",-dir)
	check(lens.fov > initial_fov+2. and lens.steering_heading().dot(dir) > .98,
			"an aerial spin rotated the camera or hid the landing")
	lens.free()
	return before

func free_look(hz: int) -> void:
	var lens := Rig.new()
	root.add_child(lens)
	lens.reset_chase(Vector3.ZERO,Vector3.FORWARD,&"surf")
	var input := InputEventJoypadMotion.new()
	input.device = 3
	input.axis = JOY_AXIS_RIGHT_X
	input.axis_value = .12
	lens._input(input)
	for i in hz: lens.advance(1./hz,Vector3.ZERO,Vector3.ZERO,&"surf",Vector3.FORWARD)
	check(lens.steering_heading().dot(Vector3.FORWARD)>.999, "right stick drift")
	input.axis_value = 1.
	lens._input(input)
	input.axis = JOY_AXIS_RIGHT_Y
	lens._input(input)
	for i in roundi(1.4*hz): lens.advance(1./hz,Vector3.ZERO,Vector3.ZERO,&"surf",Vector3.FORWARD)
	check(lens.global_position.y > 4. and lens.steering_heading().dot(Vector3.BACK)>.85,
			"right stick orbit lost pitch or yaw")
	lens._joy_changed(3,false)
	for i in 3*hz: lens.advance(1./hz,Vector3.ZERO,Vector3.ZERO,&"surf",Vector3.FORWARD)
	check(lens.steering_heading().dot(Vector3.FORWARD)>.999, "orbit stuck after disconnect")
	lens.free()

func shelter(hz: int) -> void:
	var lens := Rig.new()
	root.add_child(lens)
	crest = 2.
	lens.set_surface_height(func(at: Vector2) -> float: return crest if at.y>2. and at.y<5. else 0.)
	lens.reset_chase(Vector3.ZERO,Vector3.FORWARD,&"surf")
	lens.set_rider_anchor(Vector3.UP)
	lens.advance(1./hz,Vector3.ZERO,Vector3.ZERO,&"surf",Vector3.FORWARD)
	check(lens.global_position.y>4., "intervening crest occluded the lens")
	crest = 0.
	for i in hz: lens.advance(1./hz,Vector3.ZERO,Vector3.ZERO,&"surf",Vector3.FORWARD)
	check(lens.global_position.y<2.3, "lens stuck overhead after crest")
	# Low roof blocks the entire trailing side. The view must orbit around
	# to the exit without crossing the board or reversing steering.
	lens.reset_chase(Vector3.ZERO,Vector3.RIGHT,&"surf")
	lens.future_height = func(_q: Vector3, _lead: float) -> float: return 5.
	lens.pocket_line = func(_x: float, _z: float) -> Vector3: return Vector3.ZERO
	lens.pocket_air = func(_q: Vector3) -> float:
		fallback_calls += 1
		return 0.
	lens.set_tube_roof(func(x: float, _z: float) -> float:
		roof_calls += 1
		return .35 if x<-.5 else 3.)
	lens.set_wave_context(.9,Vector3.UP)
	var closest := INF
	roof_calls = 0
	for i in 2*hz:
		lens.advance(1./hz,Vector3.ZERO,Vector3.ZERO,&"surf",Vector3.RIGHT)
		closest = minf(closest,lens.global_position.length())
	check(lens.global_position.x>3. and closest>2., "camera cut through board in a barrel")
	check(lens.steering_heading().dot(Vector3.RIGHT)>.999, "rescue shot reversed steering")
	check(roof_calls>0 and roof_calls<260 and fallback_calls==0, "redundant cavity queries")
	lens.pocket_air = func(_q: Vector3) -> float: return .9
	for zoom: float in [.55,1.,3.]:
		lens.set_zoom_factor(zoom)
		lens.reset_chase(Vector3.ZERO,Vector3.RIGHT,&"surf")
		check(lens.global_position.x >= 4.2 and lens.global_position.x < 10.6,
				"practice start lost framing at zoom %.2f" % zoom)
	lens.free()

func run() -> void:
	var low := turn(30)
	var high := turn(60)
	check(low.distance_to(high) < .35, "30/60 Hz carve framing diverged")
	for hz: int in [30,60]:
		shelter(hz)
		free_look(hz)
	for failure in failures: printerr("FAIL: ",failure)
	if failures.is_empty(): print("PASS: chase, sightline, orbit and barrel at 30/60 Hz")
	quit(0 if failures.is_empty() else 1)
