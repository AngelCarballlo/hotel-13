extends Node3D
## Deck/soles origin; local −Z is the nose. Main owns the fixed clock: this node
## never advances from _process. Distances are metres, accelerations m/s².

signal landed(impact: float, clean: bool)
signal state_changed(previous: StringName, current: StringName)

const Gesture := preload("res://rider/gesture.gd")
const MAX_STEP := 1.0 / 60.0
const FOOT := 0.055
const FALL_TIME := 1.5
const MOUSE_POINTER := -2
# Turn rate, rail grip, longitudinal drag and minimum wave energy to plane.
const BOARDS := {
	&"shortboard": Vector4(2.45, 3.6, 1.00, 0.32),
	&"longboard": Vector4(1.72, 4.2, 0.87, 0.21),
	&"fish": Vector4(2.27, 3.0, 0.79, 0.24),
	&"gun": Vector4(1.48, 4.8, 0.81, 0.38)
}

var state: StringName = &"walk"
var velocity := Vector3.ZERO
var surface_normal := Vector3.UP
var heading := Vector3.FORWARD
var charge := 0.0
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

var _field
var _ground: Callable
var _gesture := Gesture.new()
var _enabled := true
var _camera_forward := Vector3.FORWARD
var _gesture_forward := Vector3.FORWARD
var _requested_jump := 0.0
var _jump_direction := Vector3.ZERO
var _profile: Vector4 = BOARDS[&"shortboard"]
var _yaw_speed := 0.0
var _slow_for := 0.0
var _unbalanced_for := 0.0
var _fall_elapsed := 0.0
var _air_for := 0.0
var _support_y := 0.0
var _support_rate := 0.0
var _convexity := 0.0
var _raw_normal := Vector3.UP
var _last_safe := Vector3.ZERO
var _has_safe := false
var _has_shell := false
var _has_lane := false
var _haptic_sent := false

func set_wave_field(field) -> void:
	_field = field
	_has_shell = field != null and field.has_method("shell_contact")
	_has_lane = field != null and field.has_method("tube_lane")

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
	_gesture.cancel()
	_requested_jump = 0.0
	_jump_direction = Vector3.ZERO
	charge = 0.0
	_haptic_sent = false

func begin_pointer(id: int, point: Vector2, viewport_size: Vector2) -> bool:
	if not _enabled or state == &"wipeout": return false
	if not _gesture.begin(id, point, viewport_size): return false
	# Freeze screen axes for this gesture; a chase-camera turn cannot re-steer
	# a held finger into an endless circle. A fresh press uses the new camera.
	_gesture_forward = _camera_forward
	_haptic_sent = false
	return true

func drag_pointer(id: int, point: Vector2) -> void: _gesture.drag(id, point)

func end_pointer(id: int, point: Vector2, cancelled := false) -> void:
	if not _gesture.active() or id != _gesture.pointer_id: return
	if cancelled or not _enabled:
		cancel_input()
		return
	var command: Dictionary = _gesture.release(id, point)
	if state == &"surf" and not command.is_empty():
		_requested_jump = float(command.strength)
		_jump_direction = _to_world(command.direction)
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
	paddling = false
	_slow_for = 0.0
	_unbalanced_for = 0.0
	state_changed.emit(previous, next)

func return_to_beach(point: Vector3) -> void:
	cancel_input()
	point.y = _ground_y(point.x, point.z)
	position = point
	velocity = Vector3.ZERO
	heading = Vector3.FORWARD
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
func place_on_board(point: Vector3, direction: Vector3, speed: float, t: float) -> void:
	if _field == null: return
	cancel_input()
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

func _step(dt: float, t: float) -> void:
	_gesture.advance(dt, state == &"surf")
	charge = _gesture.charge
	if charge >= 0.90 and not _haptic_sent:
		_haptic_sent = true
		if haptics_enabled and OS.has_feature("mobile") and not OS.has_feature("web"):
			Input.vibrate_handheld(18, 0.33)
	landing_compression = move_toward(landing_compression, 0.0, 2.3 * dt)
	var intent := _to_world(_gesture.steering)
	if state != &"walk": _read_water(t)
	if _requested_jump > 0.0:
		if state == &"surf": _take_off(t)
		_requested_jump = 0.0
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
	_yaw_speed = lerpf(_yaw_speed, target, 1.0 - exp(-response * dt))
	heading = heading.rotated(Vector3.UP, _yaw_speed * dt).normalized()
	lean = lerpf(lean, -_yaw_speed / maxf(rate, 0.01), 1.0 - exp(-6.0 * dt))

func _walk(intent: Vector3, dt: float, t: float) -> void:
	_turn(intent, 4.5, 11.0, dt)
	velocity = _flat(velocity).move_toward(intent * 4.45, dt * (10.0 if intent.length_squared() > 0.0001 else 14.0))
	position += velocity * dt
	position.y = _ground_y(position.x, position.z)
	if position.z < 0.18:
		var depth: float = _field.sample_height(position.x, position.z, t) - position.y
		if position.z < -0.25 and depth > 0.50:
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
	_turn(intent, 3.0, 7.0, dt)
	var target := intent * 3.30 + _flat(flow).limit_length(2.5) * 0.24
	var horizontal := _flat(velocity).move_toward(target, (3.4 if paddling else 1.0) * dt)
	_advance_planar(horizontal, dt)
	if _resolve_shore(t): return
	_attach_water(dt, t)
	if position.z < -4.5 and effort > 0.18 and horizontal.length() > 1.60 and wave_energy >= _profile.w:
		_state(&"surf")
		landing_compression = 0.20

func _surf(intent: Vector3, dt: float, t: float) -> void:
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

func _advance_planar(v: Vector3, dt: float) -> void:
	velocity.x = v.x
	velocity.z = v.z
	position.x += v.x * dt
	position.z += v.z * dt

func _resolve_shore(t: float) -> bool:
	if position.z < -3.0: return false
	var terrain := _ground_y(position.x, position.z)
	var water: float = _field.sample_height(position.x, position.z, t)
	if position.z > 0.25 or water - terrain < 0.22:
		# Above the shoreline, keep the entire ballistic arc. The dry sand
		# takes over contact only on an actual descending touchdown.
		if state == &"air":
			if position.y > terrain + FOOT or velocity.y >= 0.0: return true
			var impact := maxf(-velocity.y, 0.0)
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

func _take_off(t: float) -> void:
	var speed := _flat(velocity).length()
	var up_face := maxf(0.0, -heading.dot(_flat(surface_normal)))
	var lip := wave_energy * clampf(0.24 + 2.65 * _convexity + 0.85 * up_face, 0.0, 1.18)
	var upward := 0.95 + _requested_jump * (1.68 + minf(speed * 0.095, 0.90) + lip * 3.35)
	velocity += _jump_direction * (0.55 + _requested_jump * 1.45) + heading * lip * 0.62
	velocity.y = upward + clampf(_support_rate, -1.0, 2.4) * 0.50
	last_takeoff = {"time": t, "position": position, "speed": speed, "lip": lip, "vertical": velocity.y}
	_air_for = 0.0
	_state(&"air")

func _air(intent: Vector3, dt: float, t: float) -> void:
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
	cancel_input()
	_fall_elapsed = 0.0
	wipeout_progress = 0.0
	last_landing = {"time": t, "position": position, "clean": false, "impact": impact, "alignment": alignment, "reason": reason}
	_state(&"wipeout")
	landed.emit(impact, false)

func _fall(dt: float, t: float) -> void:
	_fall_elapsed += dt
	wipeout_progress = minf(_fall_elapsed / FALL_TIME, 1.0)
	_advance_planar(_flat(velocity) * exp(-2.8 * dt), dt)
	var water: float = _field.sample_height(position.x, position.z, t)
	var old_y := position.y
	position.y = water + FOOT - 0.80 * sin(wipeout_progress * PI)
	velocity.y = (position.y - old_y) / dt
	lean *= exp(-3.0 * dt)
	if _fall_elapsed + 0.00001 < FALL_TIME: return
	var safe := position
	# Try a nearby shoulder before the last clear patch; no lives, no menu.
	for offset in [Vector3.ZERO, Vector3(1.6, 0, 1.3), Vector3(-1.6, 0, 1.3), Vector3(0, 0, 3.0), Vector3(0, 0, -3.0)]:
		var candidate: Vector3 = position + offset
		candidate.y = _field.sample_height(candidate.x, candidate.z, t)
		if candidate.y - _ground_y(candidate.x, candidate.z) > 0.6 and _field.tube_amount(candidate + Vector3.UP * 0.7, t) < 0.27:
			safe = candidate
			break
		if _has_safe and position.distance_to(_last_safe) < 8.0: safe = _last_safe
	place_on_board(safe, heading, 2.9, t)
	landing_compression = 0.26

func _orient(dt: float) -> void:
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
