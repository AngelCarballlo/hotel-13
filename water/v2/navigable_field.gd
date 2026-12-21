extends RefCounted
## Common live water authority for rider, camera, mesh and effects.
## Height and flow sampling read the latest completed physical tick; caller-
## supplied time for the thin breaking shell is separate from bulk interpolation.

const Coast := preload("res://water/v2/coastal_state.gd")
const N_EPS := 0.35

var coastal := Coast.new()
var breaker: Object
var _carry := 0.0


func reset(compact := false) -> bool:
	_carry = 0.0
	return coastal.reset(compact)


func advance(delta: float) -> bool:
	if not is_finite(delta) or delta < 0.0:
		return false
	_carry += minf(delta,0.12)
	var before := epoch()
	var accepted := true
	while _carry + 1e-10 >= coastal.step_seconds:
		if not coastal.step():
			accepted = false
			break
		_carry = maxf(0.0,_carry-coastal.step_seconds)
	if epoch() != before and is_instance_valid(breaker):
		breaker.advance(float(epoch()-before)*coastal.step_seconds,time())
	return accepted


func epoch() -> int:
	return coastal.tick


func time() -> float:
	return float(epoch())*coastal.step_seconds


func sample_height(x: float, z: float, _t: float) -> float:
	return coastal.face_at(x,z).x


func sample_normal(x: float, z: float, t: float) -> Vector3:
	var gx := (sample_height(x+N_EPS,z,t)-sample_height(x-N_EPS,z,t))/(2.0*N_EPS)
	var gz := (sample_height(x,z+N_EPS,t)-sample_height(x,z-N_EPS,t))/(2.0*N_EPS)
	return Vector3(-gx,1.0,-gz).normalized()


func sample_velocity(x: float, z: float, _t: float) -> Vector3:
	var face := coastal.face_at(x,z)
	if face.z < 0.03:
		return Vector3.ZERO
	var previous := coastal.previous_face(x,z)
	var spatial := (coastal.face_at(x,z+N_EPS).x-coastal.face_at(x,z-N_EPS).x)/(2.0*N_EPS)
	var vertical := (face.x-previous.x)/coastal.step_seconds + face.y*spatial
	return Vector3(0.0,clampf(vertical,-12.0,12.0),face.y)


func wave_energy(x: float, z: float, t: float) -> float:
	var face := coastal.face_at(x,z)
	if face.z < 0.30:
		return 0.0
	var slope := sample_normal(x,z,t).z
	var steep := smoothstep(0.04,0.48,slope)
	return clampf(0.80*steep+0.20*smoothstep(0.24,2.1,absf(face.y)),0.0,1.0)


func tube_amount(p: Vector3, t: float) -> float:
	if not is_instance_valid(breaker):
		return 0.0
	return clampf(float(breaker.tube_amount(p,t)),0.0,1.0)


func shell_contact(p: Vector3, t: float, radius: float) -> bool:
	return is_instance_valid(breaker) and breaker.shell_contact(p,t,radius)


func fluid_segments(p: Vector3, t: float) -> Array:
	if is_instance_valid(breaker):
		return breaker.fluid_segments(p,t)
	var bulk := coastal.face_at(p.x,p.z)
	if bulk.z <= 0.00005:
		return []
	return [{"is_bulk":true,"bottom_y":bulk.w,"top_y":bulk.x,"normal":sample_normal(p.x,p.z,t),
		"velocity":sample_velocity(p.x,p.z,t)}]
