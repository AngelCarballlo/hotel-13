extends RefCounted
## One pointer owns a gesture. A moving finger carves for the entire press; holding
## still first arms takeoff. Direction uses Godot screen coordinates (up is −Y).

enum Mode { IDLE, PENDING, STEER, COMPRESS }
const ARM_SECONDS := 0.30
const FULL_SECONDS := 0.87
var steering := Vector2.ZERO
var charge := 0.0
var mode := Mode.IDLE
var pointer_id := -99
var _origin := Vector2.ZERO
var _offset := Vector2.ZERO
var _elapsed := 0.0
var _slop := 12.0
var _radius := 70.0

func active() -> bool:
	return mode != Mode.IDLE

func begin(id: int, point: Vector2, viewport_size: Vector2) -> bool:
	if active(): return false
	pointer_id = id
	_origin = point
	_offset = Vector2.ZERO
	_elapsed = 0.0
	charge = 0.0
	steering = Vector2.ZERO
	var short_edge := minf(viewport_size.x, viewport_size.y)
	_slop = clampf(short_edge * 0.016, 5.0, 14.0)
	_radius = maxf(short_edge * 0.095, _slop * 4.0)
	mode = Mode.PENDING
	return true

func drag(id: int, point: Vector2) -> void:
	if not active() or id != pointer_id: return
	_offset = point - _origin
	var pixels := _offset.length()
	if mode == Mode.PENDING and pixels > _slop:
		mode = Mode.STEER
	if mode == Mode.STEER:
		var amount := clampf(inverse_lerp(_slop, _radius, pixels), 0.0, 1.0)
		steering = _offset.normalized() * sqrt(amount)

func advance(dt: float, may_charge: bool) -> void:
	if not active(): return
	_elapsed += maxf(dt, 0.0)
	if mode == Mode.PENDING and _elapsed >= ARM_SECONDS and may_charge:
		mode = Mode.COMPRESS
	if mode == Mode.COMPRESS:
		if may_charge:
			charge = clampf((_elapsed - ARM_SECONDS) / (FULL_SECONDS - ARM_SECONDS), 0.0, 1.0)
		else:
			mode = Mode.STEER
			charge = 0.0
			drag(pointer_id, _origin + _offset)

func release(id: int, point: Vector2) -> Dictionary:
	if not active() or id != pointer_id: return {}
	drag(id, point)
	var jump := {}
	if mode == Mode.COMPRESS and charge > 0.06 and _offset.length() > _slop * 1.20:
		jump = {"strength": charge, "direction": _offset.normalized()}
	cancel()
	return jump

func cancel() -> void:
	mode = Mode.IDLE
	pointer_id = -99
	steering = Vector2.ZERO
	charge = 0.0
	_elapsed = 0.0
	_offset = Vector2.ZERO
