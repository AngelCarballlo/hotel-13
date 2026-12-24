extends SceneTree
## Exercise actual input events and rail physics on a known, stationary face.
const Rider := preload("res://prototype/analytic_surf_controller.gd")

class FlatWater extends RefCounted:
	var line_z := INF
	func sample_height(_x: float, _z: float, _t: float) -> float: return 0.
	func sample_normal(_x: float, _z: float, _t: float) -> Vector3: return Vector3.UP
	func sample_velocity(_x: float, _z: float, _t: float) -> Vector3: return Vector3.ZERO
	func shell_contact(_p: Vector3, _t: float, _r: float) -> bool: return false
	func ride_line(_x: float, _z: float, _t: float) -> Vector3: return Vector3(line_z, 0., 0.)

var failed := false
var field := FlatWater.new()
var rider := Rider.new()
var now := 0.
var hz := 60

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ", label, " at ", hz, " Hz")

func reset(board := &"shortboard", guided := false, direction := Vector3.RIGHT) -> void:
	now = 0.
	rider.set_board_profile(board)
	rider.start_ride(Vector3.ZERO, direction, 12., now, guided)

func advance(seconds: float) -> void:
	var dt := 1. / hz
	for tick in roundi(seconds * hz):
		now += dt
		rider.advance(dt, now)

func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event, true)

func stick(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	root.push_input(event, true)

func button(down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_A
	event.pressed = down
	root.push_input(event, true)

func jumps() -> void:
	reset()
	key(KEY_SPACE, true)
	advance(.1)
	key(KEY_SPACE, false)
	advance(.1)
	check(rider.state == &"air", "space release did not launch")
	var tap := rider.velocity.y
	advance(2.)
	check(rider.state == &"surf" and rider.last_landing.get("clean", false), "straight landing")
	reset()
	button(true)
	advance(.6)
	check(rider.charge > .95 and rider.state == &"surf", "controller hold")
	button(false)
	advance(.1)
	check(rider.velocity.y > tap + 1.5, "charging did not add takeoff height")
	advance(2.)
	check(rider.state == &"surf", "controller landing")
	reset()
	key(KEY_SPACE, true)
	advance(.3)
	rider.set_controls_enabled(false)
	rider.set_controls_enabled(true)
	key(KEY_SPACE, false)
	advance(.1)
	check(rider.last_takeoff.is_empty() and rider.charge == 0., "cancelled jump survived pause")

func touch_trim() -> void:
	var start := Vector2(158., 252.)
	for flick: bool in [false, true]:
		reset()
		rider.begin_pointer(2, start, Vector2(320.,568.))
		advance(.8)
		check(rider.lip_crouch > .9 and rider.velocity.x < 9., "hold to trim")
		var release := start + (Vector2.UP * 65. if flick else Vector2.ONE)
		rider.drag_pointer(2,release)
		rider.end_pointer(2,release)
		advance(.1)
		check((rider.state == &"air") == flick, "charged thumb release")

	for cancel: bool in [true, false]:
		reset()
		rider.begin_pointer(3, start, Vector2(320.,568.))
		advance(.07)
		rider.drag_pointer(3, start + Vector2.UP * 65.)
		rider.end_pointer(3, start + Vector2.UP * 65., cancel)
		advance(.1)
		check((rider.state == &"air") != cancel, "short flick or cancelled touch")

func handling() -> void:
	reset()
	advance(1.)
	var free_speed := rider.velocity.x
	reset(&"fish")
	advance(1.)
	check(rider.velocity.x > free_speed + .1, "fish drag")
	reset()
	key(KEY_SHIFT, true)
	advance(1.)
	key(KEY_SHIFT, false)
	var slow := rider.velocity.x
	check(slow < free_speed - 2. and slow > 2. and rider.lip_crouch > .9, "tail brake and crouch")
	reset()
	stick(JOY_AXIS_TRIGGER_LEFT, .5)
	advance(1.)
	check(rider.velocity.x > slow + .5 and rider.velocity.x < free_speed - .5, "analog trigger pressure")
	reset()
	stick(JOY_AXIS_LEFT_X, .08)
	advance(.2)
	check(absf(rider.heading.z) < .001, "stick drift")
	stick(JOY_AXIS_LEFT_X, .35)
	advance(.4)
	var small := rider.heading.z
	reset()
	stick(JOY_AXIS_LEFT_X, 1.)
	advance(.4)
	var sharp := rider.heading.z
	check(small > .01 and small < sharp * .6, "stick precision")
	check(rider.velocity.normalized().z < sharp - .002, "no lateral fin slip in a fast turn")
	advance(.4)
	stick(JOY_AXIS_LEFT_X, 0.)
	advance(.067)
	stick(JOY_AXIS_LEFT_X, -1.)
	advance(1.2)
	check(rider.heading.z < -.7, "crossing the dead zone reset the cutback")
	reset(&"gun")
	stick(JOY_AXIS_LEFT_X, 1.)
	advance(.4)
	check(rider.heading.z < sharp - .1, "gun turn radius")

func aerial() -> void:
	for side: int in [-1,1]:
		reset()
		key(KEY_SPACE,true)
		advance(.6)
		key(KEY_SPACE,false)
		advance(.1)
		stick(JOY_AXIS_LEFT_X,side)
		advance(.5)
		check(rider.heading.x < -.75 and absf(rider.velocity.z)<.01, "rotation bent trajectory")
		advance(.55)
		stick(JOY_AXIS_LEFT_X,0.)
		advance(.45)
		check(rider.last_landing.get("spin",false), "full rotation landing")
	reset()
	key(KEY_SPACE,true)
	advance(.6)
	key(KEY_SPACE,false)
	advance(1.14)
	stick(JOY_AXIS_LEFT_X,1.)
	advance(.45)
	check(not rider.last_landing.get("clean",true), "late rotation skipped skid")

func practice() -> void:
	field.line_z = 3.
	for direction: Vector3 in [Vector3.LEFT, Vector3.RIGHT]:
		reset(&"shortboard", true, direction)
		advance(.8)
		check(rider.position.z > 1. and rider.heading.dot(direction) > .6, "practice trim")
		reset(&"shortboard", true, direction)
		stick(JOY_AXIS_LEFT_Y, -1.)
		advance(.2)
		stick(JOY_AXIS_LEFT_Y, 0.)
		advance(.6)
		check(absf(rider.position.z) < .02, "practice assist reclaimed steering")
	field.line_z = INF

func beach_landing() -> void:
	reset()
	rider.set_ground_height(func(x, _z): return 0.1 if x > 4. else -15.)
	key(KEY_SPACE, true)
	key(KEY_SPACE, false)
	advance(2.)
	check(rider.last_landing.get("reason", "") == "sand" and rider.state == &"walk", "sand landing")
	check(rider.landing_compression == 0. and rider.lip_crouch == 0., "landing pose stuck on beach")
	rider.set_ground_height(func(_x, _z): return -15.)

func run() -> void:
	root.add_child(rider)
	rider.easy_handling = true
	rider.set_wave_field(field)
	rider.set_ground_height(func(_x, _z): return -15.)
	for rate: int in [30, 60]:
		hz = rate
		jumps()
		aerial()
		touch_trim()
		handling()
		practice()
		beach_landing()
	rider.free()
	if not failed: print("analytic_handling: jump, cancel, trim, analog pressure and board response OK")
	quit(1 if failed else 0)
