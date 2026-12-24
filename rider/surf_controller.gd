extends Node3D
## Deck/soles origin; local −Z is the nose. Main owns the fixed clock: this node
## never advances from _process. Distances are metres, accelerations m/s².

signal water_entry(point: Vector3, incident: Vector3, impulse: float, flight: float)
signal landed(impact: float, clean: bool)
signal state_changed(previous: StringName, current: StringName)

const Gesture := preload("res://rider/gesture.gd")
const Buoyancy := preload("res://water/v2/buoyancy.gd")
const BulkProbe := preload("res://rider/bulk_probe.gd")
const BedContact := preload("res://rider/bed_contact.gd")
# Effective board + rider hull in metres/kg, not shortboard catalogue volume.
const HULL_MASS := 82.0
const HULL_COM_OFFSET := 0.24
const HULL_PROBE_RADIUS := 0.125
const HULL_PROBE_VOLUME := 0.038
const MAX_STEP := 1.0 / 60.0
const FOOT := 0.055
const WADE_MAX_DEPTH := 0.50
const SHALLOW_SHORE_DEPTH := 0.22
const FALL_TIME := 1.5
const PEARL_DECK_DEPTH := 0.37
const PEARL_FULL_DEPTH := 0.82
const PEARL_EXPOSURE := 0.12
const MOUSE_POINTER := -2
# Turn rate, rail grip, longitudinal drag and minimum wave energy to plane.
const BOARDS := {
	&"shortboard": Vector4(2.45, 3.6, 1.00, 0.32),
	&"longboard": Vector4(1.72, 4.2, 0.87, 0.21),
	&"fish": Vector4(2.27, 3.0, 0.79, 0.24),
	&"gun": Vector4(1.48, 4.8, 0.81, 0.38)
}

## Used by the run timer; an idle spawn or gentle touch cannot start a run.
var easy_input_active: bool:
	get:
		return easy_handling and (_gesture.steering.length_squared() > .0225 or _requested_jump > 0.0 or _intentional_flight)
var easy_handling := false:
	set(value):
		easy_handling = value
		_gesture.easy = value
		_gesture.steer_only = value and _steer_only_gesture()
var state: StringName = &"walk"
var velocity := Vector3.ZERO
var surface_normal := Vector3.UP
var heading := Vector3.FORWARD
var charge := 0.0
var jump_armed: bool:
	get: return state == &"surf" and _gesture.jump_armed() and _can_launch()
var lean := 0.0                 # Positive = rider leans right.
var steer: float:
	get: return lean
var paddling := false
var landing_compression := 0.0
var wipeout_progress := 0.0
var wave_energy := 0.0
var tube_amount := 0.0
var board_profile: StringName = &"shortboard"
var haptics_enabled := true
var last_landing: Dictionary = {} # Emitted impact is relative to the moving face.
var last_takeoff: Dictionary = {}

## Physical values are zero in non-surf legacy states and read-only to callers.
var physical_wetted_fraction := 0.0
var physical_planing := 0.0
## Latest contact from the authoritative bulk. Overhead breaking water is excluded.
var deck_submergence := 0.0
var slow_surf_time: float:
	get: return _slow_for

## Duck-typed on purpose: the real field and test doubles both provide only the
## methods the controller probes with has_method (shell_contact, tube_lane).
var _field
var _hydro: Buoyancy
var _physical_sampler: Callable
var _physical_pitch := 0.0
var _physical_bank := 0.0
var _pitch_rate := 0.0
var _bank_rate := 0.0
var _physical_dry_for := 0.0
var _pearling_exposure := 0.0
var _bed := BedContact.new()
var _bulk := BulkProbe.new()
var _lip_speed := 0.0
var _physical_impact_speed := 0.0
var _physical_ground_relative := Vector3.ZERO
var _ground: Callable
var _pump_load := 0.0
var _speed_trim := 0.0
var _glide_window := 0.0
var _paddle_axis := Vector2.ZERO
var _gesture := Gesture.new()
var _enabled := true
var _camera_forward := Vector3.FORWARD
var _gesture_forward := Vector3.FORWARD
var _screen_axis := Vector2.ZERO
var _rail_response := 0.0
var _requested_jump := 0.0
var _jump_window := 0.0
var _jump_direction := Vector3.ZERO
var _profile: Vector4 = BOARDS[&"shortboard"]
var _yaw_speed := 0.0
var _last_step_direction := Vector3.ZERO
var _slow_for := 0.0
var _unbalanced_for := 0.0
var _fall_elapsed := 0.0
var _regrip := false
var _extension := 0.0 # Remaining leg extension, never a motor in flat water.
var _air_for := 0.0
var _intentional_flight := false
var _support_y := 0.0
var _support_rate := 0.0
var _convexity := 0.0
var _raw_normal := Vector3.UP
var _last_safe := Vector3.ZERO
var _has_safe := false
var _has_shell := false
var _has_lane := false
var _haptic_sent := false
# Keyboard / gamepad stick and jump button (easy handling only).
var _key_axis := Vector2.ZERO
var _wave_flight := false # Auto crest jumps only spin on a full-side thumb.
var _ride_for := 0.0 # Time on the face since the last touchdown.

## The analytic route keeps its thumb flick as well as natural crest launches.
func _steer_only_gesture() -> bool: return true

func _init() -> void:
	_bed.ground = _ground_y
	_bulk.radius = HULL_PROBE_RADIUS
	_bulk.volume = HULL_PROBE_VOLUME

func set_wave_field(field) -> void:
	_field = field
	_has_shell = field != null and field.has_method("shell_contact")
	_has_lane = field != null and field.has_method("tube_lane")

## Opt-in for the shared water-v2 clock; an invalid Callable restores legacy.
## `sampler(point,t)` supplies water intervals; only `is_bulk` segments support surfing.
func enable_physical_water(sampler: Callable) -> void:
	_physical_sampler = sampler
	_bulk.sampler = sampler
	_reset_physical_pose()
	if not sampler.is_valid() or _hydro != null: return
	_hydro = Buoyancy.new()
	_hydro.tangent_drag_coefficient = 0.048
	_hydro.normal_drag_coefficient = 1.45
	_hydro.effective_linear_drag_m_s = 0.48
	for x in [-0.25,0.25]:
		for z in [-0.70,0.70]:
			_hydro.add_probe(Vector3(x,-0.296,z),HULL_PROBE_RADIUS,HULL_PROBE_VOLUME,0.037)

func set_ground_height(sampler: Callable) -> void: _ground = sampler

func set_board_profile(kind: StringName) -> void:
	if BOARDS.has(kind):
		board_profile = kind
		_profile = BOARDS[kind]

func set_camera_heading(forward: Vector3) -> void:
	forward.y = 0.0
	if forward.length_squared() > 0.0001: _camera_forward = forward.normalized()

func set_controls_enabled(value: bool) -> void:
	_enabled = value
	if not value: cancel_input()

func cancel_input() -> void:
	_paddle_axis = Vector2.ZERO
	_glide_window = 0.0
	_gesture.cancel()
	_screen_axis = Vector2.ZERO
	_rail_response = 0.0
	_regrip = false
	_extension = 0.0
	_requested_jump = 0.0
	_jump_window = 0.0
	_jump_direction = Vector3.ZERO
	charge = 0.0
	_haptic_sent = false

func begin_pointer(id: int, point: Vector2, viewport_size: Vector2) -> bool:
	if not _enabled or not _gesture.begin(id, point, viewport_size): return false
	# Re-gripping while already paddling fast is a deliberate flat-water
	# pop-up. An uninterrupted outbound paddle must never stand by itself.
	_paddle_axis = Vector2.ZERO
	_glide_window = 1.0 if state == &"swim" and _flat(velocity).length() > 3.2 else 0.0
	# On a wipeout a fresh press may set up the next line, but cannot charge
	# a jump, steer the submerged board, or cut the contact animation short.
	if state == &"wipeout":
		_gesture.mode = Gesture.Mode.STEER
		_regrip = true
	# Freeze screen axes for this gesture; a chase-camera turn cannot re-steer
	# a held finger into an endless circle. A fresh press uses the new camera.
	_gesture_forward = _camera_forward
	_screen_axis = Vector2.ZERO
	_haptic_sent = false
	return true

func drag_pointer(id: int, point: Vector2) -> void:
	if id != _gesture.pointer_id: return
	var previous: Vector2 = _gesture.steering
	_gesture.drag(id, point, state == &"surf" or state == &"air")
	# Committing to the shoulder after an outbound stroke is the same cue as
	# catching a normal wave; no new button or secret second gesture required.
	if state == &"swim" and _flat(velocity).length_squared()>10.24:
		var next := _gesture.steering
		if next.length_squared() > .36:
			next = next.normalized()
			if _paddle_axis == Vector2.ZERO:
				_paddle_axis = next
			elif _paddle_axis.dot(next) < .65:
				_glide_window = 1.0
				_paddle_axis = next
	# A held thumb keeps its world line. After the camera follows a turn,
	# compare against the last committed axis, not the last motion event:
	# a slow arc and a single flick should both steer in the current view.
	var axis := _gesture.steering
	if axis.is_zero_approx():
		_screen_axis = Vector2.ZERO
	elif axis.length_squared() > .0225:
		var direction := axis.normalized()
		if _screen_axis.is_zero_approx() or _screen_axis.dot(direction) < .96:
			if _gesture_forward.dot(_camera_forward) < .5:
				_gesture_forward = _camera_forward
			_screen_axis = direction
	if state == &"surf" and previous.distance_squared_to(axis) > .0001:
		_rail_response = .25

func end_pointer(id: int, point: Vector2, cancelled := false) -> void:
	if not _gesture.active() or id != _gesture.pointer_id: return
	if cancelled or not _enabled:
		cancel_input()
		return
	if state == &"surf" and not _gesture.steering.is_zero_approx():
		_rail_response = .25
	var can_pump := _gesture.may_pump()
	var depth: float = _gesture.charge
	var command: Dictionary = _gesture.release(id, point)
	_regrip = false
	if _jump_charge_contact() and not command.is_empty() and (not easy_handling or state != &"swim"):
		_requested_jump = float(command.strength)
		_jump_window = 0.22 if easy_handling else 0.12
		_jump_direction = heading if easy_handling and command.direction == Vector2.UP else _to_world(command.direction)
	elif state == &"surf" and can_pump and depth > 0.16 and physical_planing > 0.1:
		# Extend out of the crouch to pump; flicking instead is still an ollie.
		_extension = depth
	charge = 0.0

func _unhandled_input(event: InputEvent) -> void:
	# Only begin *after* Controls have had first refusal (pause never moves us).
	if not _enabled or _gesture.active() or event.device == InputEvent.DEVICE_ID_EMULATION: return
	var taken := false
	if event is InputEventScreenTouch and event.pressed and not event.is_canceled():
		taken = begin_pointer(event.index, event.position, get_viewport().get_visible_rect().size)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		taken = begin_pointer(MOUSE_POINTER, event.position, get_viewport().get_visible_rect().size)
	if taken: get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	# Capture only the owner while pressed, including a release over the HUD.
	if not _gesture.active() or event.device == InputEvent.DEVICE_ID_EMULATION: return
	var id: int = _gesture.pointer_id
	if event is InputEventScreenDrag and event.index == id:
		drag_pointer(id, event.position)
	elif event is InputEventScreenTouch and event.index == id and not event.pressed:
		end_pointer(id, event.position, event.is_canceled())
	elif id == MOUSE_POINTER and event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT: drag_pointer(id, event.position)
		else: cancel_input()
	elif id == MOUSE_POINTER and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		end_pointer(id, event.position, event.is_canceled())
	else: return
	get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if _gesture: cancel_input()

## The finger wins; otherwise keyboard/gamepad.
func _stick() -> Vector2:
	return _gesture.steering if _gesture.active() else _key_axis

func _read_keys(dt: float) -> void:
	if not easy_handling or not _enabled or not is_inside_tree():
		_key_axis = Vector2.ZERO
		return
	var axis := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	var wasd := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	_key_axis = (axis + wasd).limit_length()
	if not _gesture.active(): _gesture_forward = _camera_forward

## Scripted jump request (no player binding). The launch itself
## still needs the board to be touching water.
func ollie(strength := 0.65) -> void:
	if not _enabled or not _jump_charge_contact(): return
	_requested_jump = clampf(strength, 0.0, 1.0)
	_jump_window = 0.25
	_jump_direction = heading

func _to_world(screen_dir: Vector2) -> Vector3:
	return _right(_gesture_forward) * screen_dir.x - _gesture_forward * screen_dir.y

static func _right(forward: Vector3) -> Vector3: return Vector3(-forward.z, 0.0, forward.x)
static func _flat(v: Vector3) -> Vector3: return Vector3(v.x, 0.0, v.z)

func _ground_y(x: float, z: float) -> float:
	if _ground.is_valid(): return float(_ground.call(x, z))
	return z * (0.29 if z < 0.0 else 0.07)

func _state(next: StringName) -> void:
	if next == state: return
	var previous := state
	state = next
	if next!=&"air": _intentional_flight = false
	if next==&"surf": _ride_for = 0.0
	deck_submergence = 0.0
	_last_step_direction = Vector3.ZERO
	var continuous_ride := (previous == &"surf" and next == &"air") or (previous == &"air" and next == &"surf")
	if not continuous_ride:
		_speed_trim = 0.0
		_pump_load = 0.0
	else:
		_speed_trim *= 0.5
		_pump_load *= 0.5
	_extension = 0.0
	_pearling_exposure = 0.0
	if next != &"surf" and next != &"air":
		physical_wetted_fraction = 0.0
		physical_planing = 0.0
	paddling = false
	_slow_for = 0.0
	_unbalanced_for = 0.0
	state_changed.emit(previous, next)

func return_to_beach(point: Vector3) -> void:
	cancel_input()
	_reset_physical_pose()
	point.y = _ground_y(point.x, point.z)
	position = point
	velocity = Vector3.ZERO
	heading = Vector3.FORWARD
	_last_step_direction = Vector3.ZERO
	surface_normal = Vector3.UP
	basis = Basis.IDENTITY
	_yaw_speed = 0.0
	lean = 0.0
	wipeout_progress = 0.0
	landing_compression = 0.0
	wave_energy = 0.0
	tube_amount = 0.0
	_has_safe = false
	_state(&"walk")

## Also used to place the rider on a chosen break when starting a session.
func place_on_board(point: Vector3, direction: Vector3, speed: float, t: float, recovering := false) -> void:
	if _field == null: return
	if not recovering: cancel_input()
	_reset_physical_pose()
	position = point
	heading = _flat(direction).normalized()
	if heading.length_squared() < 0.01: heading = Vector3.RIGHT
	velocity = heading * maxf(speed, 0.0)
	_yaw_speed = 0.0
	lean = 0.0
	wipeout_progress = 0.0
	_state(&"surf")
	_snap_support(t)
	_read_water(t)
	if tube_amount < 0.18: _remember_clear()
	_orient(1.0)

func advance(delta: float, t: float) -> void:
	if delta <= 0.0 or _field == null: return
	# Do not integrate a suspended browser tab's wall-clock gap as a giant step.
	var frame := minf(delta, 0.12)
	var count := maxi(1, ceili(frame / MAX_STEP - 0.000001))
	var dt := frame / float(count)
	for i in count: _step(dt, t - float(count - i - 1) * dt)

# Momentary gaps over chop do not cancel a deliberate hold. Actual takeoff
# still needs physical contact; a release in the gap is buffered briefly.
func _jump_charge_contact() -> bool:
	return state == &"surf" or (easy_handling and state == &"air" and not _intentional_flight and _air_for < 0.18)


func _step(dt: float, t: float) -> void:
	_read_keys(dt)
	_rail_response = maxf(0.0, _rail_response - dt)
	_gesture.advance(dt,_jump_charge_contact())
	# Preserve world direction throughout each steady drag. A deliberate hold
	# back at neutral lets the next correction use the view the player now sees.
	if state != &"wipeout" and _gesture.neutral_time >= Gesture.RECENTER_SECONDS:
		_gesture_forward = _camera_forward
	charge = _gesture.charge
	if charge >= 0.90 and not _haptic_sent:
		_haptic_sent = true
		if haptics_enabled and OS.has_feature("mobile") and not OS.has_feature("web"):
			Input.vibrate_handheld(18, 0.33)
	landing_compression = move_toward(landing_compression, 0.0, 2.3 * dt)
	var intent := _to_world(_stick())
	if easy_handling and (state == &"surf" or state == &"air"):
		# Board-relative: left/right carve, up pumps, down brakes. The camera
		# can move freely without ever re-aiming a held input.
		var stick := _stick()
		# The gesture already removes touch slop. Set a single progressive
		# rail angle; weighting its length again squares small corrections.
		var turn := stick.x
		intent = heading.rotated(Vector3.UP, -turn * 0.92) if absf(turn) > 0.02 else Vector3.ZERO
	if state != &"walk": _read_water(t)
	if _requested_jump > 0.0:
		if state == &"surf" and _can_launch() and _jump_window > 0.0:
			_take_off(t)
			_requested_jump = 0.0
		elif not _jump_charge_contact() or _jump_window <= 0.0:
			_requested_jump = 0.0
		_jump_window -= dt
	match state:
		&"walk": _walk(intent, dt, t)
		&"swim": _swim(intent, dt, t)
		&"surf": _surf(intent, dt, t)
		&"air": _air(intent, dt, t)
		&"wipeout": _fall(dt, t)
	_orient(dt)

func _read_water(t: float) -> void:
	wave_energy = clampf(float(_field.wave_energy(position.x, position.z, t)), 0.0, 1.0)
	tube_amount = clampf(float(_field.tube_amount(position + Vector3.UP * 0.65, t)), 0.0, 1.0)

func _turn(intent: Vector3, rate: float, response: float, dt: float) -> void:
	var target := 0.0
	if intent.length_squared() > 0.0001:
		var error := heading.signed_angle_to(intent.normalized(), Vector3.UP)
		target = clampf(error * 3.6, -rate, rate) * minf(intent.length() * 1.35, 1.0)
	if state == &"surf" and _physical_sampler.is_valid() and not easy_handling and _rail_response > 0.0:
		# Unload the previous rail quickly on release or countersteer. Keep
		# board-specific turn limits and the water-relative fin constraint.
		var attack := smoothstep(0.0, .15, _rail_response)
		if target * _yaw_speed < 0.0:
			response *= 1.0 + 1.4 * attack
		elif absf(target) < absf(_yaw_speed):
			response *= 1.0 + .8 * attack
		else:
			response *= lerpf(1.0, 1.45, attack * smoothstep(.15, .95, intent.length()))
	_yaw_speed = lerpf(_yaw_speed, target, 1.0 - exp(-response * dt))
	heading = heading.rotated(Vector3.UP, _yaw_speed * dt).normalized()
	lean = lerpf(lean, -_yaw_speed / maxf(rate, 0.01), 1.0 - exp(-6.0 * dt))

func _walk(intent: Vector3, dt: float, t: float) -> void:
	# Loose dry sand gives underfoot. Swash adds resistance relative to the flow.
	var depth_m := 0.0
	if position.z < 1.0:
		depth_m = clampf(_field.sample_height(position.x,position.z,t)-position.y,0.0,0.5)
	var traction := lerpf(0.82,1.0,smoothstep(0.0,0.045,depth_m))
	var accel := 10.0 if intent.length_squared() > 0.0001 else 14.0
	velocity = _flat(velocity).move_toward(intent * (6.4 if easy_handling else 4.45), dt * accel * traction)
	if depth_m > 0.0:
		var current: Vector3 = _flat(_field.sample_velocity(position.x,position.z,t))
		var slip := velocity-current
		velocity -= slip * (1.0-exp(-0.95*depth_m*slip.length()*dt))
	# A brief cross-step or reversal can end while the body is still turning.
	# Finish facing the last real stride, even after friction stops the feet.
	# Current alone is not a stride; neither the camera nor idle sets a bearing.
	if intent.length_squared() > 0.0001 and velocity.length_squared() > 0.04 and velocity.dot(intent)>0.0:
		_last_step_direction = velocity.normalized()
	_turn(intent if intent.length_squared()>0.0001 else _last_step_direction, 4.5, 11.0, dt)
	position += velocity * dt
	position.y = _ground_y(position.x, position.z)
	if position.z < 0.18:
		var depth: float = _field.sample_height(position.x, position.z, t) - position.y
		if position.z < -0.25 and depth > WADE_MAX_DEPTH:
			_state(&"swim")
			velocity *= 0.79
			_snap_support(t)
			return
	var dx := _ground_y(position.x - 0.35, position.z) - _ground_y(position.x + 0.35, position.z)
	var dz := _ground_y(position.x, position.z - 0.35) - _ground_y(position.x, position.z + 0.35)
	surface_normal = Vector3(dx, 0.70, dz).normalized()

func _swim(intent: Vector3, dt: float, t: float) -> void:
	var flow: Vector3 = _field.sample_velocity(position.x, position.z, t)
	var effort := intent.length()
	paddling = effort > 0.12
	if _paddle_axis == Vector2.ZERO and effort > .60:
		_paddle_axis = _stick().normalized()
	_turn(intent, 4.5, 10.0, dt)
	# A thumb moving about half its travel already establishes a useful
	# paddle cadence. Keep the centre dead zone, light trim and full reach;
	# a small deliberate shoulder turn should not brake the swimmer to zero.
	var stroke := intent * (2.12 - 1.12 * effort) if _physical_sampler.is_valid() else intent
	var calm := 1.0 - smoothstep(0.06,0.28,wave_energy) if _physical_sampler.is_valid() else 0.0
	# Keep precise paddling in the shallow shore break; beyond that band
	# the same thumb input travels quickly enough to reach the next peak.
	var open_water := calm * smoothstep(2.9,4.2,position.y-_ground_y(position.x,position.z))
	var paddle_speed := (5.0 if easy_handling else 3.30) + 1.75 * open_water
	var target := stroke * paddle_speed + _flat(flow).limit_length(2.5) * 0.24
	var horizontal := _flat(velocity).move_toward(target, (5.2 + 1.8 * open_water if paddling else 1.0) * dt)
	if _physical_sampler.is_valid():
		# The board still floats while prone. A collapsing sheet can shove
		# the paddler back without forcing them to stand on the foam.
		horizontal += _flat(_body_drag(Basis.IDENTITY,dt,t)) * (dt/HULL_MASS)
	_advance_planar(horizontal, dt)
	if _resolve_shore(t): return
	_attach_water(dt, t)
	# Start the pop-up while the shoulder is still building. Waiting for
	# maximum steepness leaves the rider directly under the falling jet.
	var threshold := _profile.w
	if _physical_sampler.is_valid() and position.z < -8.0:
		threshold *= 0.48
	# Sets on this beach travel towards +Z. Paddling nose-first through a
	# set is not a request to stand up. Wait for a turn towards the shoulder;
	# use the actual board heading, not a single new drag sample.
	var lining_up := not _physical_sampler.is_valid() or (heading.z > -0.15 and horizontal.z > -0.35 and intent.z > -0.15)
	var catch_wave := lining_up and effort > 0.18 and horizontal.length() > 1.60 and wave_energy >= threshold
	_glide_window = maxf(0.0,_glide_window-dt)
	var open_glide := _glide_window>0.0 and open_water > .65 and effort > .60 and horizontal.dot(intent.normalized()) > 3.4
	# Remount from an ordinary stroke instead of a second grip.
	if easy_handling and effort > 0.18 and horizontal.length_squared() > 5.29:
		open_glide = true
	if position.z < -4.5 and (catch_wave or open_glide):
		_glide_window = 0.0
		if _physical_sampler.is_valid() and not _standing_clear(t): return
		_state(&"surf")
		landing_compression = 0.20

## A prone paddler should not stand through the liquid. Query the same
## finite chest volume as the upright hull, before the state/impulse changes.
## Waiting here keeps paddle control and its existing real water drag.
func _standing_clear(t: float) -> bool:
	var chest := position + Vector3.UP * 1.02
	for layer in _physical_sampler.call(chest,t):
		if layer.is_bulk: continue
		var overlap := minf(chest.y+0.22,layer.top_y)-maxf(chest.y-0.22,layer.bottom_y)
		if overlap > 0.04: return false
	return true

func _surf(intent: Vector3, dt: float, t: float) -> void:
	if _physical_sampler.is_valid():
		_surf_physical(intent,dt,t)
		return
	var flow: Vector3 = _field.sample_velocity(position.x, position.z, t)
	var v := _flat(velocity)
	var speed := v.length()
	var planing := smoothstep(1.5, 7.0, speed)
	_turn(intent, _profile.x * lerpf(0.63, 1.03, planing), 5.3, dt)
	var side := _right(heading)
	var relative := v - _flat(flow) * 0.32
	var longitudinal := heading.dot(relative)
	var lateral := side.dot(relative)
	# Gravity projected onto the wet face; it helps downhill and opposes climbs.
	var down_face := _flat(surface_normal)
	var accel := down_face * (9.81 * surface_normal.y * 0.90)
	# A planing rail holds across the face. Keep all acceleration along the
	# nose: climbing still costs speed; pointing downhill still releases it.
	var rail_trim := planing * clampf(wave_energy + 0.12, 0.0, 1.0) * 0.68
	accel -= side * accel.dot(side) * rail_trim
	var uphill := maxf(-heading.dot(down_face), 0.0)
	var across := absf(heading.x)
	# Residual orbital flow in a lull may drift the board, but cannot power
	# it continually forward without an actual wave face.
	var available := wave_energy * smoothstep(0.10, 0.27, wave_energy)
	var pressure := available * (1.55 + 1.9 * across) * (1.0 - clampf(uphill * 1.15, 0.0, 0.82))
	# On the inside rail a carve can pump, but only when the moving wave supplies energy.
	var pump := available * minf(absf(_yaw_speed), 1.3) * planing * 0.48
	accel += heading * (pressure + pump)
	accel -= heading * longitudinal * (0.065 + 0.026 * absf(longitudinal)) * _profile.z
	accel -= side * lateral * (_profile.y + absf(lean) * 1.1) * lerpf(0.52, 1.0, planing)
	# A pocket supplies lateral support, not a rail: steering across the face
	# releases this small assist completely, so the mouth remains an actual exit.
	if tube_amount > 0.10 and _has_lane and across > 0.55:
		var lane: Vector3 = _field.tube_lane(position.x, t)
		# Estimate the local moving pocket, not a prescribed world-space path.
		var next_lane: Vector3 = _field.tube_lane(position.x + v.x * 0.08, t + 0.08)
		var drift := clampf((next_lane.z - lane.z) / 0.08, -3.0, 3.0)
		var support := clampf((lane.z - position.z) * 2.8 + (drift - v.z) * 1.5, -3.6, 3.6)
		accel.z += support * tube_amount * (1.0 - smoothstep(0.2, 0.75, absf(intent.z)))
	v = (v + accel * dt).limit_length(14.5)
	_advance_planar(v, dt)
	if _resolve_shore(t): return
	_attach_water(dt, t)
	# The knees and ankles can lie on a steep board while the torso stays
	# mostly upright. Using the full board normal wrongly hits the curling
	# rim even when there are metres of clear air above the rider.
	var body_up := Vector3.UP.lerp(surface_normal, 0.22).normalized()
	var roof_hit: bool = _has_shell and (tube_amount > 0.06 or wave_energy > 0.42) and _field.shell_contact(position + body_up * (1.04 - charge * 0.34), t, 0.14)
	var rail_stall := speed > 5.4 and absf(lateral) > 4.5 and down_face.length() > 0.51
	_unbalanced_for = _unbalanced_for + dt if (roof_hit or rail_stall) else maxf(0.0, _unbalanced_for - dt * 2.0)
	if _unbalanced_for > (0.11 if roof_hit else 0.34):
		_begin_fall(t, maxf(3.0, absf(lateral)), 0.0, "lip" if roof_hit else "rail")
		return
	if tube_amount < 0.18 and _ground_y(position.x, position.z) < _support_y - 0.8: _remember_clear()
	_slow_for = _slow_for + dt if speed < 1.62 and wave_energy < _profile.w * 0.68 else 0.0
	if _slow_for > 0.75: _state(&"swim")

func _reset_physical_pose() -> void:
	_intentional_flight = false
	_physical_pitch = 0.0
	_physical_bank = 0.0
	_pitch_rate = 0.0
	_bank_rate = 0.0
	_physical_dry_for = 0.0
	_pearling_exposure = 0.0
	_bed.clear()
	physical_wetted_fraction = 0.0
	physical_planing = 0.0

func _physical_basis() -> Basis:
	return Basis.looking_at(heading, Vector3.UP) * Basis(Vector3.RIGHT, _physical_pitch) * Basis(Vector3.FORWARD, _physical_bank)

# Integrate drag on the upper body separately from the four hull probes.
# The opening below a pitching lip is air, even below the highest water level.
func _body_drag(axis: Basis, dt: float, t: float) -> Vector3:
	_lip_speed = 0.0
	var arm := axis.y * (0.78 - charge * 0.34)
	if state == &"wipeout":
		arm = arm.lerp(Vector3.ZERO,smoothstep(0.0,0.38,wipeout_progress))
	var chest := position + axis.y * HULL_COM_OFFSET + arm
	var prone := state == &"swim"
	var half_height := 0.15 if prone else 0.22
	if prone: chest = position + heading*0.34 + Vector3.UP*0.26
	var force := Vector3.ZERO
	for layer in _physical_sampler.call(chest,t):
		if prone and layer.is_bulk: continue # bulk drift already drives the paddle
		var overlap := minf(chest.y+half_height,layer.top_y)-maxf(chest.y-half_height,layer.bottom_y)
		if overlap <= 0.0: continue
		var slip: Vector3 = layer.velocity - velocity
		var wet := overlap / (2.0*half_height)
		var area := (0.16 if prone else 0.24) * wet
		var rate: float = 0.5 * _hydro.density_kg_m3 * area * slip.length() / HULL_MASS
		var impulse := slip * (HULL_MASS * (1.0-exp(-rate*dt)))
		force += impulse / dt
		if not layer.is_bulk:
			_lip_speed = maxf(_lip_speed,slip.length()*sqrt(wet))
	if prone: return force
	var torque := arm.cross(force)
	_pitch_rate += torque.dot(_right(heading))*dt/13.5
	_bank_rate += torque.dot(-axis.z)*dt/6.8
	return force

func _integrate_physical_water(dt: float, t: float, flying: bool) -> void:
	_bulk.reset()
	var hull_axis := _physical_basis()
	var center_of_mass := position + hull_axis.y * HULL_COM_OFFSET
	var side := _right(heading)
	var nose := -hull_axis.z
	var angular := side * _pitch_rate + nose * _bank_rate
	var wrench = _hydro.evaluate(Transform3D(hull_axis, center_of_mass), velocity, angular, HULL_MASS, _bulk.sample, t)
	physical_wetted_fraction = wrench.wetted_fraction
	var force: Vector3 = wrench.force + _bulk.pressure_volume * (_hydro.density_kg_m3 * _hydro.gravity_m_s2)
	var moment: Vector3 = wrench.torque
	force += _body_drag(hull_axis,dt,t)
	var bulk_normal := Vector3.UP
	var flow := Vector3.ZERO
	if _bulk.depth_weight > 0.0001:
		bulk_normal = _bulk.normal_sum.normalized() if _bulk.normal_sum.length_squared() > 0.0001 else Vector3.UP
		flow = _bulk.flow_sum / _bulk.depth_weight
		_raw_normal = bulk_normal
		surface_normal = surface_normal.lerp(bulk_normal, 1.0 - exp(-13.0 * dt)).normalized()
	var relative := velocity - flow
	_physical_impact_speed = maxf(0.0, -relative.dot(bulk_normal))
	_physical_ground_relative = _flat(relative)
	var body_speed := _physical_ground_relative.length()
	var wet_bulk := _bulk.depth_weight * 0.25

	# Dynamic lift and fin side force are separate from the solver's real
	# current-relative drag. Neither adds throttle or a centreline constraint.
	physical_planing = 0.0
	if not flying:
		physical_planing = smoothstep(2.4, 6.3, body_speed) * smoothstep(0.04, 0.37, wet_bulk)
		force += bulk_normal * (HULL_MASS * minf(3.95, 0.071 * body_speed * body_speed) * physical_planing)
		# A loaded rail redirects the flow. Pumping draws on the rider's
		# effort only during a turn on a moving face (bounded mechanical power).
		var loading := minf(1.0,absf(_yaw_speed)) * physical_planing
		# Rail lift rotates relative flow across a steep face. Perpendicular
		# to travel, it trades downhill speed for a turn back up the ramp.
		if body_speed>1.0 and wave_energy>.08:
			var across := _right(_physical_ground_relative/body_speed)
			var bite := smoothstep(1.4,3.8,body_speed)*smoothstep(.05,.4,wet_bulk)
			var turn := clampf(heading.dot(across)*3.2,-1.65,1.65)
			# Loaded bottom turn: redirect existing momentum uphill, without throttle.
			var downhill := _flat(bulk_normal).normalized()
			var uphill_request := smoothstep(0.05,0.65,-heading.dot(downhill))
			var descending := smoothstep(0.05,0.75,_physical_ground_relative.normalized().dot(downhill))
			var carve := uphill_request * descending * smoothstep(0.12,0.42,_flat(bulk_normal).length())
			turn *= 1.0 + 0.65 * carve
			# Cutback: a deliberate reversal across the shoulder loads the rail.
			# Use the lateral component of the face tangent, not a scripted path.
			var along_face := _right(downhill)
			var travel_along := _physical_ground_relative.normalized().dot(along_face)
			var requested_along := heading.dot(along_face)
			var reversal := smoothstep(0.10,0.65,-travel_along*requested_along)
			var shoulder := smoothstep(0.08,0.28,_flat(bulk_normal).length())
			var cutback := reversal * shoulder * smoothstep(2.5,5.0,body_speed)
			turn *= 1.0 + 0.45 * cutback
			turn = clampf(turn,-2.75,2.75)
			force += across*(HULL_MASS*body_speed*turn*bite*wave_energy)
		var slope_strength := smoothstep(0.08,0.40,_flat(bulk_normal).length())
		var downhill_axis := _flat(bulk_normal).normalized()
		var descent := smoothstep(0.05,0.75,heading.dot(downhill_axis))
		var ascent := smoothstep(0.05,0.65,-heading.dot(downhill_axis))
		var active_carve := smoothstep(0.12,0.65,_stick().length())
		var pump_contact := physical_planing * slope_strength * smoothstep(0.10,0.55,wave_energy)
		_pump_load = clampf(_pump_load + dt * (descent * active_carve * pump_contact * 2.4 - 0.65),0.0,1.0)
		var release := minf(_pump_load,dt * 2.8 * ascent * active_carve * pump_contact)
		_pump_load -= release
		var pump_power := 370.0 * loading * smoothstep(0.10,0.55,wave_energy) + 360.0 * release / maxf(dt,0.001)
		force += heading * (pump_power / maxf(2.4,body_speed))
		# Traverse: holding a travel direction sustains a bounded glide
		# across the lull. No input, reverse, flight and steep faces get no drive.
		# Do not clamp an actual wave's speed or overwrite its vertical response.
		if state == &"surf" and _bulk.hit >= 2:
			var input := _stick().length()
			var calm := 1.0 - smoothstep(0.12,0.48,wave_energy)
			var engaged := smoothstep(.12,.75,input) * smoothstep(-.4,.15,_speed_trim)
			var shortfall := maxf(0.0,6.8*engaged-body_speed)
			if easy_handling:
				# The board cruises by itself; pushing up pumps, down brakes.
				var pump := smoothstep(0.1,0.8,_speed_trim)
				var target_speed := lerpf(8.2,12.5,pump)
				var drive_force := clampf((target_speed - body_speed)*2.5,0.0,8.5)
				var brake_cut := smoothstep(-.7,-.2,_speed_trim)
				var board_drive := heading.slide(bulk_normal)
				force += board_drive * (HULL_MASS * drive_force * brake_cut *
					smoothstep(.015,.13,wet_bulk) * lerpf(.55,1.0,calm))
				var outgoing := maxf(0.0,velocity.z) * smoothstep(-21.0,-9.0,position.z)
				outgoing += minf(0.0,velocity.z) * (1.0-smoothstep(-362.0,-344.0,position.z))
				force -= Vector3.BACK * (HULL_MASS * outgoing * 1.25)
				var side_drift := maxf(0.0,velocity.x) * smoothstep(125.0,143.0,position.x)
				side_drift += minf(0.0,velocity.x) * (1.0-smoothstep(-149.0,-131.0,position.x))
				force -= Vector3.RIGHT * (HULL_MASS * side_drift * 1.35)
			else:
				force += heading * (HULL_MASS * minf(6.7,shortfall*3.0) * calm * smoothstep(.015,.13,wet_bulk))
		if state == &"surf" and body_speed > 0.5:
			var trim_contact := smoothstep(0.04,0.30,wet_bulk)
			var brake := smoothstep(0.15,0.85,-_speed_trim) * (1.0 - 0.65 * landing_compression)
			# Fine speed adjustment in the barrel avoids stalling under the lip.
			brake *= lerpf(1.0,0.55,smoothstep(0.10,0.75,tube_amount))
			force -= _physical_ground_relative * (HULL_MASS * 1.35 * brake * trim_contact)
			var drive := smoothstep(0.15,0.85,_speed_trim) * physical_planing * smoothstep(0.12,0.60,wave_energy)
			force += heading * (260.0 * drive / maxf(2.4,body_speed))
		if _extension > 0.0:
			# Push against the loaded face over a finite extension stroke.
			# No flat-water thrust, no extra lift, no steering assistance.
			var bite := smoothstep(0.10,0.38,_flat(bulk_normal).length()) * physical_planing
			var forward := smoothstep(0.5,2.0,heading.dot(_physical_ground_relative))
			var power := 1400.0 * _extension * bite * forward * smoothstep(0.10,0.46,wave_energy)
			force += heading * (power / maxf(2.4,body_speed))
			_extension = move_toward(_extension,0.0,dt/0.34)
		force -= side * (_physical_ground_relative.dot(side) * HULL_MASS * (1.55 + absf(lean) * 0.53 + (1.05 if easy_handling else 0.0)) * physical_planing)
		# When both feet load the deck, the rider shifts weight back over the
		# supported rail. An unbalanced rigid mass at a fixed COM otherwise
		# rolls all the way to the safety stop and stays there through the ride.
		# Allow the board to bank with the face and deliberately edge into turns;
		# do not steer heading, add drive, or right a flying/falling board.
		var cross_slope := atan2(bulk_normal.dot(side), bulk_normal.y)
		var trim_bank := clampf(0.46 * cross_slope + 0.30 * lean, -0.58, 0.58)
		var bank_error := _physical_bank - trim_bank
		var excess := signf(bank_error) * maxf(absf(bank_error) - 0.12, 0.0)
		var shift := clampf(excess * 0.91 + _bank_rate * 0.066 * smoothstep(0.06,0.22,absf(bank_error)),-0.36,0.36)
		var balance_moment := HULL_MASS * 9.81 * shift if state == &"surf" else 0.0
		moment += nose * ((lean * 13.0 - balance_moment) * smoothstep(0.04,0.30,wet_bulk))
	elif physical_wetted_fraction < 0.01:
		# Only the separately specified air resistance applies to a dry board.
		force -= _flat(velocity) * (0.09 * HULL_MASS)
	velocity += force * (dt / HULL_MASS)
	center_of_mass += velocity * dt
	_pitch_rate = clampf(_pitch_rate + moment.dot(side) * dt / 13.5, -2.7, 2.7)
	_bank_rate = clampf(_bank_rate + moment.dot(nose) * dt / 6.8, -2.8, 2.8)
	_physical_pitch = clampf(_physical_pitch + _pitch_rate * dt, -0.97, 0.97)
	_physical_bank = clampf(_physical_bank + _bank_rate * dt, -1.05, 1.05)
	if absf(_physical_pitch) >= 0.97 and _pitch_rate * _physical_pitch > 0.0: _pitch_rate = 0.0
	if absf(_physical_bank) >= 1.05 and _bank_rate * _physical_bank > 0.0: _bank_rate = 0.0
	if easy_handling and not flying and state == &"surf":
		# Sticky feet: the board may bank into a turn but never rolls or digs in.
		var right := _right(heading)
		var bank_goal := clampf(atan2(surface_normal.dot(right), surface_normal.y)*0.5 + lean*0.42, -0.6, 0.6)
		var hold := 1.0-exp(-9.0*dt)
		_physical_bank = lerpf(_physical_bank, bank_goal, hold)
		_bank_rate *= 1.0-hold
		_physical_pitch = clampf(_physical_pitch, -0.45, 0.55)
	# The transform's visible origin is the deck, not the COM integrated above.
	var finished_axis := _physical_basis()
	position = center_of_mass - finished_axis.y * HULL_COM_OFFSET
	_resolve_physical_bed(finished_axis)

func _resolve_physical_bed(axis: Basis) -> void:
	_bed.resolve(position, velocity, axis)
	position = _bed.position
	velocity = _bed.velocity

func _physical_deck_depth(t: float) -> float:
	# In the shallows the ground can cut two hull probes out of the liquid.
	# Require at least two real bulk contacts and an independently covered
	# deck; the volume of an overhead sheet cannot pass either test.
	if _bulk.hit < 2 or _bulk.depth_weight < 1.1: return 0.0
	return maxf(0.0,float(_field.sample_height(position.x,position.z,t))-position.y)

func _begin_pearling(t: float) -> void:
	# Report a real water-relative or ground-normal impact to presentation;
	# this transition does not apply its own impulse or synthesize input.
	var impact := maxf(_bed.impact,maxf(_physical_impact_speed,_physical_ground_relative.length()*0.32))
	_begin_fall(t,impact,0.0,"pearling")

func _surf_physical(intent: Vector3, dt: float, t: float) -> void:
	var speed := _flat(velocity).length()
	var travel_dir := _flat(velocity).normalized() if speed > 1.0 else heading
	var trim := -_stick().y if easy_handling else intent.dot(travel_dir)
	_speed_trim = lerpf(_speed_trim,trim,1.0-exp(-8.0*dt))
	# A straight reverse gesture brakes; a diagonal reverse gesture still carves.
	var steer := intent
	# Blend steering response inside the barrel, without locking the rider to a lane.
	var barrel := smoothstep(0.10,0.75,tube_amount)
	# Below planing speed on calm water the thumb can finish a U-turn
	# without dropping to swim. On a face or at speed, reverse still brakes.
	var calm_pivot := not easy_handling and speed < 2.4 and wave_energy < 0.12 and tube_amount < 0.06 and _bulk.hit >= 2 and intent.length_squared() > .36
	if calm_pivot:
		# Sets travel shoreward (+Z). Don't start the flat-water pivot in
		# the flat-looking trough immediately ahead of a rising wave.
		var crest_ahead: float = maxf(_field.sample_height(position.x,position.z-8.0,t),
			_field.sample_height(position.x,position.z-16.0,t))
		calm_pivot = crest_ahead < position.y + 0.45
	if not easy_handling and not calm_pivot and trim < -0.65 and absf(intent.dot(_right(travel_dir))) < 0.28:
		steer = Vector3.ZERO
	# A rail can only bite a short angle ahead of its water-relative path.
	# Let the hull progressively take the cutback with its fins rather than
	# spinning the nose through 180° while momentum still points forwards.
	var rel_speed := _physical_ground_relative.length()
	if steer.length_squared()>0.0001 and _bulk.hit>=2 and rel_speed>1.0:
		var course := _physical_ground_relative/rel_speed
		var fin_load := smoothstep(0.03,0.16,physical_wetted_fraction) * smoothstep(1.0,2.4,rel_speed)
		var requested := course.signed_angle_to(steer.normalized(),Vector3.UP)
		# Ordinary trim and shoulder tracking keep their original response.
		# Only a large reversal can spin the board independently of the fin.
		var reversal := smoothstep(deg_to_rad(50),deg_to_rad(78),absf(requested))
		if reversal>0.0:
			var lead_limit := lerpf(absf(requested),deg_to_rad(29.0),fin_load*reversal)
			steer = course.rotated(Vector3.UP,clampf(requested,-lead_limit,lead_limit)) * steer.length()
	# A slow pivot turns on the spot, rather than loading the rails. Heavier
	# boards still carve differently once planing.
	var slew := maxf(_profile.x, 2.45) if calm_pivot else _profile.x
	if easy_handling:
		# Guide an outgoing line into the next rideable face. The arcade
		# course bends back before the shore, not through an invisible wall.
		var shore := smoothstep(-24.0,-11.0,position.z)
		var offshore := 1.0-smoothstep(-360.0,-340.0,position.z)
		var bearing := steer.normalized() if steer.length_squared() > .01 else heading
		var edge := shore if bearing.z >= 0.0 else offshore
		if edge > 0.0:
			var side_sign := signf(bearing.x) if absf(bearing.x) > .14 else signf(heading.x)
			var return_dir := Vector3(side_sign*.84,0.0,-.55 if bearing.z >= 0.0 else .55)
			steer = bearing.lerp(return_dir,edge).normalized()*maxf(0.75,steer.length())
		bearing = steer.normalized() if steer.length_squared() > .01 else heading
		var lateral_edge := smoothstep(120.0,145.0,position.x) if bearing.x >= 0.0 else 1.0-smoothstep(-145.0,-120.0,position.x)
		if lateral_edge > 0.0:
			var return_z := -.85 if position.z > -170.0 else .85
			var return_dir := Vector3(-signf(bearing.x)*.53,0.0,return_z)
			steer = bearing.lerp(return_dir,lateral_edge).normalized()*maxf(0.75,steer.length())
	var turn_gain := lerpf(1.55,1.15,barrel) if easy_handling else 1.0
	_turn(steer, turn_gain * slew * lerpf(0.64, 1.03, smoothstep(1.6, 7.0, speed)) * lerpf(1.0,0.82,barrel), lerpf(5.3,7.0,barrel)*turn_gain, dt)
	# A loaded trailing fin yaws a coasting hull toward its water-relative
	# course. Without this, releasing the gesture freezes the nose while the
	# swell pushes the board broadside. Do not weathercock a drifting, airborne
	# or actively carving board; this rotation is not a rider pump or throttle.
	if not easy_handling and intent.length_squared()<0.0001 and _bulk.hit>=2:
		var slip_speed := _physical_ground_relative.length()
		var load := smoothstep(0.06,0.28,physical_wetted_fraction) * smoothstep(1.0,3.8,slip_speed)
		if load>0.0:
			var slip_angle := heading.signed_angle_to(_physical_ground_relative/slip_speed, Vector3.UP)
			# Keep a quiet trim when the board is simply being carried across
			# a current. Only relax slip shared by both flow and visible travel.
			var travel := _flat(velocity)
			var course_error := heading.signed_angle_to(travel.normalized(),Vector3.UP) if travel.length_squared()>1.0 else 0.0
			var shared_slip := signf(slip_angle)*minf(absf(slip_angle),absf(course_error)) if slip_angle*course_error>0.0 else 0.0
			var fin_yaw := clampf(shared_slip*3.1,-1.7,1.7) * load
			heading = heading.rotated(Vector3.UP,fin_yaw*dt).normalized()
	_integrate_physical_water(dt, t, false)
	if easy_handling: _arcade_drive(dt)
	if _resolve_shore(t): return
	_ride_for += dt
	if easy_handling and _crest_launch(t): return
	# Only the underlying bulk counts as contact. Hysteresis avoids repeatedly
	# entering air due to one sampled patch drying near a crest or a tube seam.
	_physical_dry_for = _physical_dry_for + dt if _bulk.depth_weight < 0.035 else 0.0
	if _physical_dry_for > 0.075:
		_air_for = 0.0
		_state(&"air")
		return
	var deck_depth := _physical_deck_depth(t)
	deck_submergence = deck_depth
	if easy_handling and deck_depth > 0.11:
		# A loaded board has to follow a moving incline, not a fixed vertical
		# speed. Correct only its inward normal velocity relative to the bulk;
		# the player keeps their tangent, and the surface never pulls them down.
		var flow := _bulk.flow_sum / _bulk.depth_weight
		var distance := (deck_depth - 0.11) * _raw_normal.y
		var relative_normal := (velocity - flow).dot(_raw_normal)
		velocity += _raw_normal * maxf(0.0, minf(distance * 9.0, 1.5) - relative_normal)
		_pitch_rate = lerpf(_pitch_rate, -3.0*(_physical_pitch-0.18), 1.0-exp(-10.0*dt))
	var exposure := smoothstep(PEARL_DECK_DEPTH,PEARL_FULL_DEPTH,deck_depth)
	_pearling_exposure = _pearling_exposure + exposure * dt if exposure > 0.0 else 0.0
	if _pearling_exposure >= (0.9 if easy_handling else PEARL_EXPOSURE) or (_bed.contact and exposure > 0.0 and not easy_handling):
		_begin_pearling(t)
		return
	var body_up := Vector3.UP.lerp(surface_normal, 0.22).normalized()
	var roof_hit: bool = _has_shell and (tube_amount > 0.06 or wave_energy > 0.42) and _field.shell_contact(position + body_up * (1.04 - charge * 0.34), t, 0.14)
	var lateral := absf(_physical_ground_relative.dot(_right(heading)))
	var uphill := -_flat(surface_normal).normalized()
	var carving := smoothstep(0.1,0.7,heading.dot(uphill)) * smoothstep(0.1,0.6,intent.dot(uphill))
	var rail_stall := not easy_handling and speed > 5.4 and lateral > lerpf(4.65,5.8,carving) and _flat(surface_normal).length() > 0.51
	_unbalanced_for = _unbalanced_for + dt if (roof_hit or rail_stall) else maxf(0.0, _unbalanced_for - dt * 2.0)
	# Only a lip that really lands on the surfer knocks them off.
	var lip_limit := 9.5 if easy_handling else 3.8
	if _lip_speed > lip_limit or _unbalanced_for > ((0.75 if easy_handling else 0.11) if roof_hit else 0.34):
		_begin_fall(t, maxf(_lip_speed,maxf(3.0,lateral)),0.0,"lip" if roof_hit or _lip_speed > lip_limit else "rail")
		return
	if _bulk.hit >= 2 and deck_depth < PEARL_DECK_DEPTH and tube_amount < 0.18 and _ground_y(position.x,position.z) < position.y - 0.8: _remember_clear()
	_slow_for = _slow_for + dt if speed < 1.62 and wave_energy < _profile.w * 0.68 else 0.0
	if _slow_for > (4.0 if easy_handling else 1.25):
		_support_y = _sample_support(t)
		_support_rate = velocity.y
		_state(&"swim")

## Arcade ride: the rails take the velocity where the nose points and the
## board never stalls. Pumping (up) raises the cruise; braking (down) cuts it.
func _arcade_drive(dt: float) -> void:
	if _bulk.hit < 2: return
	var v := _flat(velocity)
	if v.length() > 0.5:
		var error := v.signed_angle_to(heading, Vector3.UP)
		if absf(error) < 2.2: v = v.rotated(Vector3.UP, error * (1.0 - exp(-3.5 * dt)))
	var trim := -_stick().y
	if trim > -0.35:
		var cruise := 7.5 + 4.5 * clampf(trim, 0.0, 1.0)
		v += heading * clampf(cruise - v.dot(heading), 0.0, 6.5 * dt)
	elif v.length() > 2.5:
		v = v.move_toward(v.normalized() * 2.5, 5.0 * dt)
	velocity.x = v.x
	velocity.z = v.z

## No jump button: riding up a face with speed and reaching where it rounds
## off throws the board into the air, faster meaning higher.
func _crest_launch(t: float) -> bool:
	var v := _flat(velocity)
	var speed := v.length()
	if _ride_for < 0.6 or speed < 5.5 or -_stick().y < -0.35 or tube_amount > 0.2: return false
	var dir := v / speed
	if dir.dot(heading) < 0.7: return false
	var here: float = _field.sample_height(position.x, position.z, t)
	var rise: float = here - _field.sample_height(position.x - dir.x * 1.6, position.z - dir.z * 1.6, t)
	if rise < 0.26: return false
	var ahead: float = _field.sample_height(position.x + dir.x * 1.6, position.z + dir.z * 1.6, t) - here
	if ahead > rise * 0.45 or not _can_launch(): return false
	_requested_jump = clampf((speed - 4.0) / 6.0, 0.45, 1.0)
	_jump_direction = heading
	_take_off(t)
	_requested_jump = 0.0
	_wave_flight = true
	return state == &"air"

func _air_physical(intent: Vector3, dt: float, t: float) -> void:
	_pump_load = move_toward(_pump_load,0.0,dt*0.8)
	_speed_trim = move_toward(_speed_trim,0.0,dt*2.0)
	# Reuse the landing substep's one surface query to spot the receiving
	# face during descent. Flatten the spin before impact, not in one frame.
	var steps := 1
	var spot_landing := 0.0
	if _intentional_flight and _air_for > 0.10 and velocity.y < 1.0:
		var gap := position.y - float(_field.sample_height(position.x, position.z, t))
		var descent := maxf(0.0, -velocity.y)
		if gap < 0.64 + descent * dt: steps = 3
		spot_landing = 1.0 - smoothstep(0.10, 0.42, maxf(0.0, gap) / maxf(1.0, descent))
	if easy_handling:
		# Free spin in the air; let go and the nose comes back to the travel line.
		var stick_x := _stick().x
		var yaw := -signf(stick_x)*smoothstep(0.55 if _wave_flight else 0.1,1.0,absf(stick_x))*7.5*dt if _intentional_flight else 0.0
		if is_zero_approx(yaw) and _flat(velocity).length_squared() > 4.0:
			# Holding a rail over a crest is still a carve, not a spin trick.
			# Stay lined up with the airborne path; allow a modest nose set
			# for the next face, without applying thrust to the flight.
			var course := _flat(velocity).normalized()
			if not _intentional_flight: course = course.rotated(Vector3.UP, -stick_x * 0.33)
			yaw = heading.signed_angle_to(course,Vector3.UP)*(1.0-exp(-5.0*dt))
		if spot_landing > 0.0 and _flat(velocity).length_squared() > 4.0:
			var spot := heading.signed_angle_to(_flat(velocity).normalized(), Vector3.UP)
			yaw = lerpf(yaw, clampf(spot * 9.0, -7.5, 7.5) * dt, spot_landing)
		heading = heading.rotated(Vector3.UP,yaw).normalized()
		lean = lerpf(lean, stick_x, 1.0-exp(-6.0*dt))
	else: _turn(intent, 3.65, 8.0, dt)
	if easy_handling and _intentional_flight:
		# Lúa brings the board back under her feet for landing. Correct tilt
		# progressively, but do not change her air path or thumb yaw.
		var settle := 1.0-exp(-8.0*dt)
		_pitch_rate = lerpf(_pitch_rate,-3.3*_physical_pitch,settle)
		_bank_rate = lerpf(_bank_rate,-3.3*_physical_bank,settle)
	var sub_dt := dt/steps
	for i in steps:
		_air_contact_step(sub_dt,t-dt+sub_dt*(i+1))
		if state!=&"air":
			# Spend the rest of the tick under real water forces, not at a
			# projected surface position. Normal surf resumes the next tick.
			for j in range(i+1,steps):
				if state==&"surf": _integrate_physical_water(sub_dt,t-dt+sub_dt*(j+1),false)
			return

func _air_contact_step(dt:float,t:float) -> void:
	_air_for += dt
	var incident := velocity
	_integrate_physical_water(dt, t, true)
	if _resolve_shore(t): return
	if _bed.contact and not easy_handling and _physical_deck_depth(t) > PEARL_DECK_DEPTH:
		_begin_pearling(t)
		return
	if _lip_speed > (9.5 if easy_handling else 3.8) or (not easy_handling and _has_shell and _air_for > 0.09 and _field.shell_contact(position + Vector3.UP * 0.70, t, 0.14)):
		_begin_fall(t, maxf(_lip_speed,maxf(2.8,velocity.length() * 0.38)),0.0,"lip")
		return
	# A single contact at the nose or a wetted sheet is not a clean landing.
	# Wait for the deeper cap overlap of the actual deck touch on a high jump.
	var min_bulk := 1.12 if _intentional_flight else .32
	if _air_for < 0.085 or _bulk.hit < 2 or _bulk.depth_weight < min_bulk: return
	if _physical_impact_speed < 0.11 and _bulk.depth_weight < 0.92: return
	var impact := _physical_impact_speed
	var flow := _bulk.flow_sum/_bulk.depth_weight
	# A rising hull leaving its launch patch may still wet two probes;
	# count only an inward landing, not the outgoing part of the jump.
	if easy_handling and _intentional_flight and _air_for < 0.22 and (velocity-flow).dot(_raw_normal) > 0.25:
		return
	var tangent := (incident-flow).slide(_raw_normal) if _intentional_flight else _physical_ground_relative
	var deck := _physical_basis()
	var forward := -deck.z.slide(_raw_normal).normalized() if _intentional_flight else heading
	var travel := tangent.length()
	var alignment := 1.0 if travel < 1.5 else tangent.dot(forward)/travel
	var deck_alignment := clampf(deck.y.dot(_raw_normal if _intentional_flight else surface_normal),0.0,1.0)
	var tracking := alignment if _intentional_flight else absf(alignment)
	var clean_angle := smoothstep(0.55,0.95,tracking) * smoothstep(0.65,0.98,deck_alignment)

	# The supported underside displaces water abruptly on contact. Its
	# effective added mass takes *inward normal* momentum only. Continue
	# with the remaining normal speed; no positive bounce or height snap.
	var water_impulse := HULL_MASS*impact
	if _intentional_flight or (easy_handling and _air_for >= 0.18):
		# Falling off a crest displaces the same water as a button-triggered jump.
		var inward := maxf(0.0,-(velocity-flow).dot(_raw_normal))
		var absorbed := inward*lerpf(.18,.66,clean_angle)
		# A well aligned planing hull can dissipate the remaining entry
		# within roughly one probe draft. Use a relative-normal impulse:
		# a rising surface counts, tangent and height are never edited.
		var draft_speed := sqrt(2.0*_hydro.gravity_m_s2*HULL_PROBE_RADIUS)
		var deck_slam := maxf(0.0,inward-draft_speed)*smoothstep(.45,.80,deck_alignment)
		absorbed = maxf(absorbed,deck_slam)
		velocity += _raw_normal*absorbed
		water_impulse = HULL_MASS*absorbed
	if impact > .65 and water_impulse > 0.0:
		var point := position
		point.y = _field.sample_height(point.x,point.z,t)
		water_entry.emit(point,incident,water_impulse,_air_for)
	var impact_limit := 16.0 if easy_handling else lerpf(9.0,11.8,clean_angle)
	var crooked := (travel > 2.0 and tracking < 0.45) or (_intentional_flight and impact > 3.9 and deck_alignment<.68)
	if impact >= impact_limit or (crooked and not easy_handling):
		_begin_fall(t, impact, alignment, "landing")
		return
	if easy_handling:
		_physical_pitch *= 0.3
	last_landing = {"time": t, "position": position, "clean": true, "impact": impact, "alignment": alignment, "quality": clean_angle, "reason": "landing"}
	landing_compression = clampf(impact / 6.0, 0.25, 1.0)
	_intentional_flight = false
	# Dissipate residual board rotation on contact, not forward momentum.
	_pitch_rate *= lerpf(0.65,0.28,clean_angle)
	_bank_rate *= lerpf(0.65,0.28,clean_angle)
	_physical_dry_for = 0.0
	# Sticking a real air pays back speed, so one jump sets up the next.
	if easy_handling and _air_for > 0.7:
		var boosted := (_flat(velocity) + heading * 3.0).limit_length(14.5)
		velocity.x = boosted.x
		velocity.z = boosted.z
	_state(&"surf")
	landed.emit(impact,true)

func _advance_planar(v: Vector3, dt: float) -> void:
	velocity.x = v.x
	velocity.z = v.z
	position.x += v.x * dt
	position.z += v.z * dt

func _resolve_shore(t: float) -> bool:
	if position.z < -3.0 and not (state == &"air" and _bed.contact): return false
	var terrain := _ground_y(position.x, position.z)
	var water: float = _field.sample_height(position.x, position.z, t)
	var depth := water-terrain
	# On actual runup the old shoreline coordinate is not enough to ground
	# the board. Above wading depth leave water contact/recovery authoritative.
	var landward_wade := position.z > 0.25 and (not _physical_sampler.is_valid() or depth <= WADE_MAX_DEPTH)
	if landward_wade or depth < SHALLOW_SHORE_DEPTH:
		# Above the shoreline, keep the entire ballistic arc. The dry sand
		# takes over contact only on an actual descending touchdown.
		if state == &"air":
			var impact := 0.0
			if _physical_sampler.is_valid():
				if not _bed.contact: return true
				impact = _bed.impact
			else:
				if position.y > terrain + FOOT or velocity.y >= 0.0: return true
				impact = maxf(-velocity.y,0.0)
			last_landing = {"time": t, "position": Vector3(position.x,terrain,position.z), "clean": true, "impact": impact, "reason": "sand"}
			landing_compression = clampf(impact / 6.0, 0.25, 1.0)
			landed.emit(impact, true)
		_state(&"walk")
		position.y = terrain
		velocity.y = 0.0
		wave_energy = 0.0
		tube_amount = 0.0
		return true
	return false

## Five contact patches. Across both axes we also estimate convexity, so
## a convex lip can launch the board differently from a flat face or trough.
func _sample_support(t: float) -> float:
	var p := position
	var side := _right(heading)
	var front: float = _field.sample_height(p.x + heading.x * 0.87, p.z + heading.z * 0.87, t)
	var rear: float = _field.sample_height(p.x - heading.x * 0.87, p.z - heading.z * 0.87, t)
	var right_h: float = _field.sample_height(p.x + side.x * 0.26, p.z + side.z * 0.26, t)
	var left_h: float = _field.sample_height(p.x - side.x * 0.26, p.z - side.z * 0.26, t)
	var center: float = _field.sample_height(p.x, p.z, t)
	var slope := heading * ((front - rear) / 1.74) + side * ((right_h - left_h) / 0.52)
	var patches := Vector3(-slope.x, 1.0, -slope.z).normalized()
	var center_n: Vector3 = _field.sample_normal(p.x, p.z, t)
	_raw_normal = patches.lerp(center_n, 0.20).normalized()
	_convexity = maxf(0.0, (2.0 * center - front - rear) / 0.7569 + (2.0 * center - right_h - left_h) / 0.0676)
	return FOOT + center * 0.50 + (front + rear) * 0.12 + (right_h + left_h) * 0.13

func _snap_support(t: float) -> void:
	_support_y = _sample_support(t)
	_support_rate = 0.0
	position.y = _support_y
	velocity.y = 0.0
	surface_normal = _raw_normal

func _attach_water(dt: float, t: float) -> void:
	var previous := _support_y
	var new_support := _sample_support(t)
	var rate := clampf((new_support - previous) / dt, -13.0, 13.0)
	# Analytic critical spring in the moving support frame. It tracks a rising
	# wave without the jitter/lag of snapping or capturing a stale height.
	var error := position.y - previous
	var relative_v := velocity.y - _support_rate
	var w := 17.0
	var j := relative_v + w * error
	var decay := exp(-w * dt)
	position.y = new_support + (error + j * dt) * decay
	velocity.y = rate + (relative_v - w * j * dt) * decay
	_support_y = new_support
	_support_rate = rate
	surface_normal = surface_normal.lerp(_raw_normal, 1.0 - exp(-19.0 * dt)).normalized()

func _can_launch() -> bool:
	if easy_handling and _physical_sampler.is_valid():
		return _bulk.hit>=1 and _bulk.depth_weight>.05 and deck_submergence<.6
	return not _physical_sampler.is_valid() or (_bulk.hit>=2 and _bulk.depth_weight>.18 and deck_submergence<.26 and _physical_ground_relative.length()>1.35)

func _take_off(t: float) -> void:
	if not _can_launch(): return
	_wave_flight = false
	_intentional_flight = _physical_sampler.is_valid()
	if _physical_sampler.is_valid():
		_sample_support(t) # Curvature only. Do not write to the board height.
		_support_rate = velocity.y
		if easy_handling and _bulk.depth_weight > .10:
			# Launch against the surface's motion beneath the moving board,
			# not its possibly lagging vertical pose on a rising shoulder.
			var flow := _bulk.flow_sum/_bulk.depth_weight
			var surface_rate := flow.y-_raw_normal.dot(_flat(velocity-flow))/maxf(.40,_raw_normal.y)
			_support_rate = maxf(_support_rate,clampf(surface_rate,-2.2,6.0))
	var speed := _flat(velocity).length()
	var up_face := maxf(0.0, -heading.dot(_flat(surface_normal)))
	var lip := wave_energy * clampf(0.24 + 2.65 * _convexity + 0.85 * up_face, 0.0, 1.18)
	var approach := smoothstep(0.08,0.65,-_flat(velocity).normalized().dot(_flat(surface_normal).normalized()))
	var aerial := smoothstep(2.5,7.0,speed) * smoothstep(0.15,0.65,lip) * approach
	var upward := 0.95 + _requested_jump * (1.68 + minf(speed * 0.095, 0.90) + lip * 3.35 + aerial * 1.65)
	if _intentional_flight:
		var packed := _requested_jump*_requested_jump*_requested_jump
		var push := smoothstep(1.35,5.0,speed)
		upward += packed*push*(1.34 + .85*lip + 1.05*aerial)
	if easy_handling and _intentional_flight:
		upward = minf((upward + 1.25 + 0.65*_requested_jump) * 1.3, 15.0)
		upward = maxf(upward, 7.5)
	velocity += _jump_direction * (0.55 + _requested_jump * 1.45) + heading * lip * (0.62 + aerial * 0.45)
	# The jump adds an impulse to the ridden face. Replacing hull velocity
	# with a world-space target makes a descending giant swell launch the
	# board through twice its intended arc, then plunge through the deck.
	velocity.y = upward + (_support_rate if _intentional_flight else clampf(_support_rate,-1.0,2.4)*.50)
	last_takeoff = {"time": t, "position": position, "speed": speed, "lip": lip, "aerial": aerial, "vertical": velocity.y}
	_air_for = 0.0
	_state(&"air")

func _air(intent: Vector3, dt: float, t: float) -> void:
	if _physical_sampler.is_valid():
		_air_physical(intent,dt,t)
		return
	_air_for += dt
	# Turns in the air orient the board, not the existing ballistic trajectory.
	_turn(intent, 3.65, 8.0, dt)
	velocity.y -= 11.65 * dt
	velocity.x *= exp(-0.09 * dt)
	velocity.z *= exp(-0.09 * dt)
	position += velocity * dt
	if _resolve_shore(t): return
	var old_support := _support_y
	_support_y = _sample_support(t)
	_support_rate = clampf((_support_y - old_support) / dt, -13.0, 13.0)
	if _air_for < 0.085 or position.y > _support_y or velocity.y >= _support_rate: return
	var flow: Vector3 = _field.sample_velocity(position.x, position.z, t)
	var relative := _flat(velocity - flow * 0.32)
	var alignment := 1.0 if relative.length() < 1.5 else relative.normalized().dot(heading)
	# The elevation change already includes slope crossed horizontally. Remove
	# its normal component only once when measuring the impact.
	var impact := maxf(0.0, (_support_rate - velocity.y) * _raw_normal.y)
	var clean := impact < 10.3 and (relative.length() < 2.0 or absf(alignment) > 0.55)
	position.y = _support_y
	surface_normal = _raw_normal
	if clean:
		last_landing = {"time": t, "position": position, "clean": true, "impact": impact, "alignment": alignment, "reason": "landing"}
		velocity.y = _support_rate
		landing_compression = clampf(impact / 6.0, 0.25, 1.0)
		_state(&"surf")
		landed.emit(impact, true)
	else: _begin_fall(t, impact, alignment, "landing")

func _remember_clear() -> void:
	_last_safe = position
	_has_safe = true

func _begin_fall(t: float, impact: float, alignment: float, reason: String) -> void:
	_intentional_flight = false
	# A held carve survives a fall. Never carry a charged launch across it.
	if _gesture.mode != Gesture.Mode.STEER: cancel_input()
	_fall_elapsed = 0.0
	_regrip = false
	wipeout_progress = 0.0
	last_landing = {"time": t, "position": position, "clean": false, "impact": impact, "alignment": alignment, "reason": reason}
	_state(&"wipeout")
	landed.emit(impact, false)

func _fall(dt: float, t: float) -> void:
	_fall_elapsed += dt
	var fall_time := 0.6 if easy_handling else FALL_TIME
	wipeout_progress = minf(_fall_elapsed / fall_time, 1.0)
	if _physical_sampler.is_valid() and last_landing.get("reason", "") != "sand":
		# Once back on the board, a held stroke can clear the falling lip
		# before standing. Use the actual liquid (bulk or jet), not air.
		var intent := _to_world(_stick())
		paddling = false
		if _fall_elapsed>.36 and intent.length_squared()>.04 and (_bulk.hit>0 or _lip_speed>.1):
			paddling = true
			var stroke := intent
			if _has_shell and _field.shell_contact(position+Vector3.UP*.7,t,.32):
				# This beach's broken water moves shoreward (+Z). Paddle out
				# of the collapsing curtain instead of remounting inside it.
				stroke = (intent + Vector3.BACK*1.35).normalized()*intent.length()
			var horizontal := _flat(velocity)
			var rowing := maxf(0.0,7.0*stroke.length()-horizontal.dot(stroke.normalized()))
			velocity += stroke.normalized()*minf(8.0,rowing*3.0)*dt
		# The submerged hull keeps its momentum. No planing while the rider
		# is off the deck and no old height-following wipeout animation.
		_integrate_physical_water(dt,t,true)
	else:
		_advance_planar(_flat(velocity) * exp(-2.8 * dt), dt)
		var water: float = _field.sample_height(position.x, position.z, t)
		var old_y := position.y
		position.y = water + FOOT - 0.80 * sin(wipeout_progress * PI)
		velocity.y = (position.y - old_y) / dt
	lean *= exp(-3.0 * dt)
	var early := _fall_elapsed + 0.00001 < fall_time
	if early and (not _regrip or _fall_elapsed < 0.70 or _gesture.steering.length_squared() < 0.09): return
	if _physical_sampler.is_valid():
		# A timed respawn into a saved "safe" column used to jump metres up
		# or down as giant crests passed. Let this same hull physically reach
		# the local surface; the fall timer is permission, not a destination.
		var water_y:float = _field.sample_height(position.x,position.z,t)
		var deck_gap := water_y-position.y
		var on_shore := water_y-_ground_y(position.x,position.z)<SHALLOW_SHORE_DEPTH
		if on_shore and _bed.contact:
			_resolve_shore(t)
			return
		if easy_handling:
			# Raise a locally submerged deck with bounded acceleration, not a
			# position reset. Never pull through a shell or drag down a jump.
			if deck_gap > 0.22 and _bulk.hit >= 2 and not (_has_shell and _field.shell_contact(position+Vector3.UP*.7,t,.32)):
				velocity.y = move_toward(velocity.y,clampf(deck_gap*4.4,1.0,4.0),dt*16.0)
		if absf(deck_gap)>.24 or _bulk.hit<2: return
		if _has_shell and _field.shell_contact(position+Vector3.UP*.7,t,.32): return
		var drift := _flat(velocity)
		if drift.length_squared()>1.0:
			heading = drift.normalized()
		_regrip = false
		_state(&"surf")
		landing_compression = .26
		return
	var safe := position
	var found_clear := false
	# Try a nearby shoulder before the last clear patch; no lives, no menu.
	for offset in [Vector3.ZERO, Vector3(1.6, 0, 1.3), Vector3(-1.6, 0, 1.3), Vector3(0, 0, 3.0), Vector3(0, 0, -3.0)]:
		var candidate: Vector3 = position + offset
		candidate.y = _field.sample_height(candidate.x, candidate.z, t)
		if candidate.y - _ground_y(candidate.x, candidate.z) > 0.6 and _field.tube_amount(candidate + Vector3.UP * 0.7, t) < 0.27:
			if _has_shell and _field.shell_contact(candidate + Vector3.UP*0.7,t,0.32): continue
			safe = candidate
			found_clear = true
			break
		if _has_safe and position.distance_to(_last_safe) < 8.0: safe = _last_safe
	if not found_clear:
		if early: return
		if _has_safe:
			safe = _last_safe
			safe.y = _field.sample_height(safe.x, safe.z, t)
		else:
			_attach_water(dt, t)
			_state(&"swim")
			return
	_regrip = false
	var drift := _flat(velocity)
	var recovery_heading := drift.normalized() if drift.length() > 1.0 else heading
	place_on_board(safe, recovery_heading, clampf(drift.length(),2.9,6.0), t, true)
	landing_compression = 0.26

func _orient(dt: float) -> void:
	if _physical_sampler.is_valid() and state in [&"surf",&"air",&"wipeout"]:
		basis = _physical_basis()
		return
	var up := surface_normal
	var roll := lean * 0.37
	if state == &"walk": roll = lean * 0.055
	elif state == &"swim": roll *= 0.3
	elif state == &"air": up = Vector3.UP; roll = lean * 0.28
	elif state == &"wipeout": up = Vector3.UP; roll = sin(wipeout_progress * PI) * 0.31
	var forward := heading.slide(up).normalized()
	if forward.length_squared() < 0.02: forward = heading
	var wanted := Basis.looking_at(forward, up.rotated(forward, roll).normalized())
	basis = basis.orthonormalized().slerp(wanted, 1.0 - exp(-13.0 * dt)).orthonormalized()
