extends RefCounted
## A single pointer steers, returns to neutral to compress, then aims a jump.

enum Mode { IDLE, PENDING, STEER, COMPRESS }

const ARM_SECONDS := .30
const FULL_SECONDS := .72
const MIN_LAUNCH_CHARGE := .16
const RECENTER_SECONDS := .12
const RECENTER_RATIO := .78

var easy := false
var steer_only := false # Arcade surf: the wave jumps, not the thumb.
var steering := Vector2.ZERO
var charge := 0.0
var mode := Mode.IDLE
var pointer_id := -99
var neutral_time := 0.0

var _press := Vector2.ZERO
var _reach := 0.0
var origin := Vector2.ZERO
var _offset := Vector2.ZERO
var _eligible_hold := 0.0
var _slop := 8.0
var radius := 50.0
var _jump_span := 22.0
var _steering_engaged := false
var _jump_aimed := false
var _aim_neutral_time := 0.0

func guide_vector() -> Vector2:
	if mode == Mode.COMPRESS:
		return (_offset / _jump_span).limit_length()
	return steering

func active() -> bool:
	return mode != Mode.IDLE

func begin(id: int, point: Vector2, viewport_size: Vector2) -> bool:
	if active(): return false
	pointer_id = id
	origin = point
	_press = point
	_reach = 0.0
	var short_edge := minf(viewport_size.x, viewport_size.y)
	_slop = clampf(short_edge * .012, 4.0, 13.0)
	radius = maxf(short_edge * .071, _slop * 4.0)
	_jump_span = maxf(_slop*2.35, short_edge*.036)
	mode = Mode.PENDING
	return true

func drag(id: int, point: Vector2, floating := false) -> void:
	if not active() or id != pointer_id: return
	_offset = point - origin
	var pixels := _offset.length()
	# A brief hesitation, before usable compression, is still a steering drag.
	if pixels > _slop and (mode == Mode.PENDING or (mode == Mode.COMPRESS and charge < MIN_LAUNCH_CHARGE)):
		mode = Mode.STEER
		charge = 0.0
	if mode == Mode.COMPRESS:
		_jump_aimed = _jump_aimed or pixels >= _jump_span
	elif mode == Mode.STEER:
		# Keep the centre within thumb reach even after a screen-wide swipe.
		# Aiming a jump always uses a fixed centre.
		if floating:
			# Preserve circular sweeps around the initial press. Pulling inward
			# instead uses the nearby centre, so a reversal takes two radii.
			var radial := point - _press
			if radial.length() >= maxf(radius, _reach - _slop):
				_reach = maxf(_reach, radial.length())
				_offset = radial.normalized() * radius
			else:
				_offset = _offset.limit_length(radius)
			# Arcade stick trails the thumb, so reversing answers at once.
			if easy: _offset = _offset.limit_length(radius)
			origin = point - _offset
			pixels = _offset.length()
		var inner := _slop * RECENTER_RATIO
		_steering_engaged = pixels > (inner if _steering_engaged else _slop)
		if _steering_engaged:
			var amount := clampf(inverse_lerp(inner, radius, pixels), 0.0, 1.0)
			steering = _offset / pixels * (amount * (1.55 - .55 * amount) * smoothstep(0.0, .13, amount))
			neutral_time = 0.0
			_eligible_hold = 0.0
		else:
			steering = Vector2.ZERO

func advance(dt: float, may_charge: bool) -> void:
	if not active(): return
	var step := maxf(dt, 0.0)
	if mode == Mode.STEER:
		neutral_time = neutral_time + step if not _steering_engaged else 0.0
		if _steering_engaged:
			return
	# Arcade: a held thumb only ever steers. Jumps come from the wave.
	if steer_only:
		return
	if may_charge:
		_eligible_hold += step
	else:
		_eligible_hold = 0.0
	var arm := 0.18 if easy else ARM_SECONDS
	var full := 0.54 if easy else FULL_SECONDS
	if mode != Mode.COMPRESS and _eligible_hold >= arm:
		mode = Mode.COMPRESS
		_jump_aimed = false
		_aim_neutral_time = 0.0
		neutral_time = 0.0
	if mode == Mode.COMPRESS:
		if not may_charge:
			mode = Mode.STEER
			_eligible_hold = 0.0
			charge = 0.0
			drag(pointer_id, origin + _offset)
			return
		charge = clampf((_eligible_hold - arm) / (full - arm), 0.0, 1.0)
		# After aiming a jump, returning to the centre is a deliberate cancel.
		# Simply holding without ever aiming remains the normal pump gesture.
		var back_to_centre := _jump_aimed and _offset.length_squared() <= pow(_slop*RECENTER_RATIO,2)
		_aim_neutral_time = _aim_neutral_time + step if back_to_centre else 0.0
		if _aim_neutral_time >= RECENTER_SECONDS:
			mode = Mode.STEER
			_eligible_hold = 0.0
			charge = 0.0

func jump_armed() -> bool:
	return mode == Mode.COMPRESS and charge >= MIN_LAUNCH_CHARGE

func may_pump() -> bool:
	return mode == Mode.COMPRESS and not _jump_aimed

func release(id: int, point: Vector2) -> Dictionary:
	if not active() or id != pointer_id: return {}
	drag(id, point)
	var jump := {}
	if easy and not steer_only and mode == Mode.PENDING:
		jump = {"strength": 0.55, "direction": Vector2.UP}
	elif jump_armed() and (easy or _offset.length() >= _jump_span):
		var direction := _offset.normalized() if _offset.length() >= _jump_span else Vector2.UP
		jump = {"strength": maxf(charge,0.42) if easy else charge, "direction": direction}
	cancel()
	return jump

func cancel() -> void:
	mode = Mode.IDLE
	pointer_id = -99
	steering = Vector2.ZERO
	charge = 0.0
	neutral_time = 0.0
	_eligible_hold = 0.0
	_offset = Vector2.ZERO
	_steering_engaged = false
	_jump_aimed = false
	_aim_neutral_time = 0.0
