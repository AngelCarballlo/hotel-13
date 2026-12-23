extends RefCounted
## Common live water authority for rider, camera, mesh and effects.
## Height and flow sampling read the latest completed physical tick; caller-
## supplied time for the thin breaking shell is separate from bulk interpolation.

const Coast := preload("res://water/v2/coastal_state.gd")
const N_EPS := 0.35

var coastal := Coast.new()
var breaker: Object
var profile_cpu: Callable
var _carry := 0.0
var _face_cache: Dictionary = {}
var _cache_epoch := -1

# Exact-coordinate cache, valid only for the committed hydraulic epoch.
func _face(x: float, z: float) -> Vector4:
	if _cache_epoch != coastal.tick:
		_face_cache.clear()
		_cache_epoch = coastal.tick
	var key := Vector2(x,z)
	if _face_cache.has(key):
		return _face_cache[key]
	var value := coastal.face_at(x,z)
	if _face_cache.size() < 2048:
		_face_cache[key] = value
	return value


func reset(compact := false) -> bool:
	_carry = 0.0
	_face_cache.clear()
	_cache_epoch = -1
	return coastal.reset(compact)


func advance(delta: float) -> bool:
	if not is_finite(delta) or delta < 0.0:
		return false
	_carry += minf(delta,0.12)
	var before := epoch()
	var accepted := true
	var profiling := profile_cpu.is_valid()
	var solver_started := Time.get_ticks_usec() if profiling else 0
	while _carry + 1e-10 >= coastal.step_seconds:
		if not coastal.step():
			accepted = false
			break
		_carry = maxf(0.0,_carry-coastal.step_seconds)
	var breaker_started := Time.get_ticks_usec() if profiling else 0
	if epoch() != before and is_instance_valid(breaker):
		breaker.advance(float(epoch()-before)*coastal.step_seconds,time())
	if profiling:
		profile_cpu.call(breaker_started-solver_started,Time.get_ticks_usec()-breaker_started)
	return accepted


func epoch() -> int:
	return coastal.tick


func time() -> float:
	return float(epoch())*coastal.step_seconds


func sample_height(x: float, z: float, _t: float) -> float:
	return _face(x,z).x


func sample_normal(x: float, z: float, t: float) -> Vector3:
	var gx := (sample_height(x+N_EPS,z,t)-sample_height(x-N_EPS,z,t))/(2.0*N_EPS)
	var gz := (sample_height(x,z+N_EPS,t)-sample_height(x,z-N_EPS,t))/(2.0*N_EPS)
	return Vector3(-gx,1.0,-gz).normalized()


func sample_velocity(x: float, z: float, _t: float) -> Vector3:
	var face := _face(x,z)
	if face.z < 0.03:
		return Vector3.ZERO
	var previous := coastal.previous_face(x,z)
	var spatial := (_face(x,z+N_EPS).x-_face(x,z-N_EPS).x)/(2.0*N_EPS)
	var vertical := (face.x-previous.x)/coastal.step_seconds + face.y*spatial
	# The moving giant face reaches ~19 m/s locally. Keep a finite guard
	# while preserving actual fluid motion used by the board and spray.
	var bound := 28.0 if coastal.plunge else 12.0
	var alongshore:=0.0
	if coastal.plunge and coastal.plunge.whole_sea:
		# Horizontal velocity points normal to the same refracted crest as
		# the mesh. Keep its scalar magnitude; don't add energy at the tips.
		var ratio:=coastal.plunge.across_at(x,z,time())
		var shoreward:=face.y/sqrt(1.+ratio*ratio)
		alongshore=shoreward*ratio
		if absf(alongshore)>.0001:
			var gx:=(_face(x+N_EPS,z).x-_face(x-N_EPS,z).x)/(2.*N_EPS)
			vertical+=alongshore*gx+(shoreward-face.y)*spatial
		return Vector3(alongshore,clampf(vertical,-bound,bound),shoreward)
	return Vector3(0.0,clampf(vertical,-bound,bound),face.y)


func wave_energy(x: float, z: float, t: float) -> float:
	var face := _face(x,z)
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
	var bulk := _face(p.x,p.z)
	if bulk.z <= 0.00005:
		return []
	return [{"is_bulk":true,"bottom_y":bulk.w,"top_y":bulk.x,"normal":sample_normal(p.x,p.z,t),
		"velocity":sample_velocity(p.x,p.z,t)}]
