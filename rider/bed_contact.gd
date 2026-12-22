extends RefCounted
## Solid seabed contact for the board's keel. Water height is never corrected:
## only this step's solid overlap is pushed out, and only the inward normal
## speed is removed (inelastic). Reads inputs, writes `position`/`velocity`.

# Solid terrain uses the real keel, not the larger fluid displacement caps.
const KEEL_CONTACTS = [Vector3(0,-0.052,0), Vector3(0,-0.045,-0.60), Vector3(0,-0.045,0.60)]

## Ground height `(x, z) -> float`; set by the owner.
var ground: Callable

var position := Vector3.ZERO
var velocity := Vector3.ZERO
var contact := false
var impact := 0.0


func clear() -> void:
	contact = false
	impact = 0.0


func resolve(from_position: Vector3, from_velocity: Vector3, axis: Basis) -> void:
	position = from_position
	velocity = from_velocity
	clear()
	if position.y - _ground_y(position.x, position.z) > 1.4: return
	var penetration := 0.0
	var hit := position
	for offset: Vector3 in KEEL_CONTACTS:
		var keel := position + axis * offset
		var overlap := _ground_y(keel.x, keel.z) - keel.y
		if overlap > penetration:
			penetration = overlap
			hit = keel
	if penetration <= 0.0: return
	# Correct only this step's solid overlap; no water height correction.
	position.y += penetration
	contact = true
	var dx := _ground_y(hit.x-0.25, hit.z) - _ground_y(hit.x+0.25, hit.z)
	var dz := _ground_y(hit.x, hit.z-0.25) - _ground_y(hit.x, hit.z+0.25)
	var normal := Vector3(dx, 0.50, dz).normalized()
	impact = maxf(0.0, -velocity.dot(normal))
	velocity += normal * impact # inelastic: remove inward normal speed only


func _ground_y(x: float, z: float) -> float:
	return float(ground.call(x, z))
