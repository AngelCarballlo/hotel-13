extends RefCounted
## Depth-averaged cross-shore flow in SI units; +z points to the beach.
## One transect, not 3D fluid or a dispersive deep-water solver. Use an offshore
## wave envelope as forcing and an external crest model for a plunging lip.
## Hydrostatic reconstruction: Audusse et al., doi:10.1137/S1064827503431090.

const GRAVITY := 9.81
const MAX_CELLS := 512
const WET_EPS := 0.00005 # m; retain film mass but do not divide momentum by it.
const CFL_LIMIT := 0.45

var _bed := PackedFloat64Array()
var _sills := PackedFloat64Array()
var _h := PackedFloat64Array()
var _q := PackedFloat64Array()
var _next_h := PackedFloat64Array()
var _next_q := PackedFloat64Array()
var _prev_h := PackedFloat64Array()
var _prev_q := PackedFloat64Array()
var _prepared := false
var _z0 := 0.0
var _dz := 0.25
var _dt := 1.0 / 120.0
var _viscosity := 0.012
var _drag := 0.018
var _level := 0.0
var _tick := 0


## Equally spaced cell centres, y=0 is the datum for heights. State is preallocated.
## Viscosity is a depth-integrated effective eddy coefficient (m²/s), not molecular viscosity.
func setup(bed: PackedFloat64Array, z0: float, dz: float, fixed_dt: float = 1.0 / 120.0,
		viscosity: float = 0.012, bottom_drag: float = 0.018) -> bool:
	if bed.size() < 2 or bed.size() > MAX_CELLS:
		return false
	if not is_finite(z0) or not is_finite(dz) or dz <= 0.0 or not is_finite(fixed_dt) or fixed_dt <= 0.0:
		return false
	if not is_finite(viscosity) or viscosity < 0.0 or not is_finite(bottom_drag) or bottom_drag < 0.0:
		return false
	for y in bed:
		if not is_finite(y):
			return false
	_bed = bed.duplicate()
	_sills.resize(_bed.size()+1)
	_sills[0] = _bed[0]
	for i in range(1, _bed.size()):
		_sills[i] = maxf(_bed[i-1], _bed[i])
	_sills[_bed.size()] = _bed[-1]
	_z0 = z0
	_dz = dz
	_dt = fixed_dt
	_viscosity = viscosity
	_drag = bottom_drag
	_h.resize(_bed.size())
	_q.resize(_bed.size())
	_next_h.resize(_bed.size())
	_next_q.resize(_bed.size())
	_prev_h.resize(_bed.size())
	_prev_q.resize(_bed.size())
	return reset()


## Offsets are relative to the still-water level. Velocities are depth averaged (+z).
func reset(level: float = 0.0, surface_offsets: PackedFloat64Array = PackedFloat64Array(),
		velocities: PackedFloat64Array = PackedFloat64Array()) -> bool:
	if _bed.is_empty() or not is_finite(level):
		return false
	var offsets := not surface_offsets.is_empty()
	var currents := not velocities.is_empty()
	if (offsets and surface_offsets.size() != _bed.size()) or (currents and velocities.size() != _bed.size()):
		return false
	for i in _bed.size():
		var h := maxf(0.0, level + (surface_offsets[i] if offsets else 0.0) - _bed[i])
		var q := h * velocities[i] if currents else 0.0
		if not is_finite(h) or not is_finite(q):
			return false
		_next_h[i] = h
		_next_q[i] = q if h > WET_EPS else 0.0
	_prepared = false
	_swap_buffers()
	_tick = 0
	_level = level
	return true


## Advances one configured tick. Landward end reflects; keep it above run-up.
## With no incident state (NaN), offshore is an extrapolated outflow. Otherwise
## with subcritical flow the incident pair drives only the entering characteristic.
## An unsafe full step may be retried at smaller time steps. If no bounded
## subdivision passes the CFL/finite checks, state and clock stay unchanged.
func step(sea_eta: float = NAN, sea_u: float = 0.0) -> bool:
	return prepare_step(sea_eta,sea_u) and commit_step()

## Scratch state is invisible until the owning coastal clock commits all strips.
func prepare_step(sea_eta: float = NAN, sea_u: float = 0.0) -> bool:
	if _prepare_single(sea_eta,sea_u):
		return true
	var original_h := _h.duplicate()
	var original_q := _q.duplicate()
	var original_dt := _dt
	for subdivisions in [2,4,8,16,32,64]:
		_h = original_h.duplicate()
		_q = original_q.duplicate()
		_dt = original_dt / float(subdivisions)
		var accepted := true
		for substep in range(subdivisions):
			if not _prepare_single(sea_eta,sea_u):
				accepted = false
				break
			if substep < subdivisions-1:
				_h = _next_h.duplicate()
				_q = _next_q.duplicate()
		_h = original_h.duplicate()
		_q = original_q.duplicate()
		_dt = original_dt
		if accepted:
			_prepared = true
			return true
	_prepared = false
	return false


func _prepare_single(sea_eta: float = NAN, sea_u: float = 0.0) -> bool:
	_prepared = false
	if _bed.is_empty() or is_inf(sea_eta) or not is_finite(sea_u):
		return false
	var n := _bed.size()
	var rate := _dt / _dz
	var diff := _viscosity / _dz
	var diff_cfl := 2.0 * diff * rate
	var drag_rate := _dt * _drag
	var bl := _bed[0]
	var hl := _h[0]
	var momentum_l := _q[0]
	var ul := momentum_l / hl if hl > WET_EPS else 0.0
	var water_speed := sqrt(GRAVITY * hl)
	if not is_nan(sea_eta) and ul >= -water_speed:
		var outer_h := maxf(0.0, sea_eta - bl)
		var outer_c := sqrt(GRAVITY * outer_h)
		if sea_u >= outer_c:
			hl = outer_h
			ul = sea_u
		else:
			var incoming := sea_u + 2.0 * outer_c
			var outgoing := ul - 2.0 * water_speed
			var ghost_c := maxf(0.0, (incoming - outgoing) * 0.25)
			hl = ghost_c * ghost_c / GRAVITY
			ul = 0.5 * (incoming + outgoing) if hl > WET_EPS else 0.0
	# Offshore edge (no diffusion through the boundary).
	var inner_h := _h[0]
	var inner_u := momentum_l / inner_h if inner_h > WET_EPS else 0.0
	var sl := absf(inner_u) + sqrt(GRAVITY * inner_h)
	var a := maxf(absf(ul) + sqrt(GRAVITY * hl), sl)
	if not is_finite(a) or a * rate + diff_cfl > CFL_LIMIT:
		return false
	var rl := maxf(0.0, bl + hl - bl)
	var rr := maxf(0.0, bl + inner_h - bl)
	var ql := rl * ul
	var qr := rr * inner_u
	var left_mass := 0.5 * (ql + qr - a * (rr - rl))
	var left_momentum := 0.5 * (ql * ul + qr * inner_u - a * (qr - ql)) \
		- 0.25 * GRAVITY * (rr - rl) * (rr + rl)
	hl = inner_h
	ul = inner_u
	for edge in range(1, n):
		var br := _bed[edge]
		var hr := _h[edge]
		var momentum_r := _q[edge]
		var ur := momentum_r / hr if hr > WET_EPS else 0.0
		var sr := absf(ur) + sqrt(GRAVITY * hr)
		a = maxf(sl, sr)
		if not is_finite(a) or a * rate + diff_cfl > CFL_LIMIT:
			return false

		# Hydrostatic reconstruction over a shared sill. Keep operation order
		# (including the pressure residual) identical to the boundary edges.
		var sill := _sills[edge]
		rl = maxf(0.0, bl + hl - sill)
		rr = maxf(0.0, br + hr - sill)
		ql = rl * ul
		qr = rr * ur
		var mass := 0.5 * (ql + qr - a * (rr - rl))
		var advective := 0.5 * (ql * ul + qr * ur - a * (qr - ql))
		advective -= diff * minf(rl, rr) * (ur - ul)
		var pressure_jump := 0.25 * GRAVITY * (rr - rl) * (rr + rl)
		var new_h := hl - rate * (mass - left_mass)
		var new_q := momentum_l - rate * (advective + pressure_jump - left_momentum)
		if not is_finite(new_h) or new_h < -0.00000001 or not is_finite(new_q):
			return false
		_next_h[edge - 1] = maxf(0.0, new_h)
		var next_q := 0.0
		if new_h > WET_EPS:
			# Semi-implicit positive quadratic drag cannot invert the current.
			next_q = new_q / (1.0 + drag_rate * absf(new_q / (new_h * new_h)))
			# Thin wetting fronts cannot carry arbitrarily fast jets.
			if new_h < 0.045:
				var front_speed := 3.0 * sqrt(GRAVITY * maxf(new_h,0.001))
				next_q = clampf(next_q, -new_h * front_speed, new_h * front_speed)
		_next_q[edge - 1] = next_q
		left_mass = mass
		left_momentum = advective - pressure_jump
		bl = br
		hl = hr
		ul = ur
		sl = sr
		momentum_l = momentum_r

	# Reflect the interior velocity at the beach edge. No diffusion through it.
	rl = maxf(0.0, bl + hl - bl)
	ql = rl * ul
	qr = rl * -ul
	var reflective_mass := 0.5 * (ql + qr - sl * (rl - rl))
	var reflective_advective := 0.5 * (ql * ul + qr * -ul - sl * (qr - ql))
	var reflective_pressure := 0.25 * GRAVITY * (rl - rl) * (rl + rl)
	var last_h := hl - rate * (reflective_mass - left_mass)
	var last_q := momentum_l - rate * (reflective_advective + reflective_pressure - left_momentum)
	if not is_finite(last_h) or last_h < -0.00000001 or not is_finite(last_q):
		return false
	_next_h[n - 1] = maxf(0.0, last_h)
	var boundary_q := 0.0
	if last_h > WET_EPS:
		boundary_q = last_q / (1.0 + drag_rate * absf(last_q / (last_h * last_h)))
		if last_h < 0.045:
			var front_speed := 3.0 * sqrt(GRAVITY * maxf(last_h,0.001))
			boundary_q = clampf(boundary_q, -last_h * front_speed, last_h * front_speed)
	_next_q[n - 1] = boundary_q

	_prepared = true
	return true


func commit_step() -> bool:
	if not _prepared:
		return false
	_prepared = false
	_swap_buffers()
	_tick += 1
	return true


func discard_step() -> void:
	_prepared = false


func tick_count() -> int:
	return _tick


## (surface y, depth-mean landward speed, column depth, bed y).
## Zero column is dry, even though its reported surface y equals the bed.
## A request outside this transect returns NaNs, not fabricated deep water.
func sample(z: float) -> Vector4:
	return _sample(z, _h, _q)


func sample_previous(z: float) -> Vector4:
	return _sample(z, _prev_h, _prev_q) if _tick > 0 else sample(z)


func _sample(z: float, height: PackedFloat64Array, momentum: PackedFloat64Array) -> Vector4:
	if _bed.is_empty() or not is_finite(z):
		return Vector4(NAN, NAN, NAN, NAN)
	var pos := (z - _z0) / _dz
	if pos < -0.0000001 or pos > _bed.size() - 1 + 0.0000001:
		return Vector4(NAN, NAN, NAN, NAN)
	var clamped := clampf(pos, 0.0, _bed.size() - 1)
	var i := mini(floori(clamped), _bed.size() - 2)
	var fraction := clamped - i
	var b := lerpf(_bed[i], _bed[i + 1], fraction)
	var h := lerpf(height[i], height[i + 1], fraction)
	var q := lerpf(momentum[i], momentum[i + 1], fraction)
	return Vector4(b + h, q / h if h > WET_EPS else 0.0, h, b)


## Finite-depth Airy dispersion: (phase speed, envelope/group speed), m/s.
## https://ocw.mit.edu/courses/2-016-hydrodynamics-13-012-fall-2005/8f21a5cde79c7f8bd8dc435d5b6e902b_2005reading7.pdf
static func dispersive_speeds(period: float, depth: float) -> Vector2:
	if not is_finite(period) or period <= 0.0 or not is_finite(depth) or depth <= 0.0:
		return Vector2(NAN, NAN)
	var omega := TAU / period
	var k_deep := omega * omega / GRAVITY
	# Both asymptotes are lower bounds of the positive root. Twice their max
	# brackets the root of k tanh(kh) = omega²/g for any finite positive kh.
	var lo := maxf(k_deep, omega / sqrt(GRAVITY * depth))
	var hi := lo * 2.0
	if not is_finite(hi) or hi <= 0.0:
		return Vector2(NAN, NAN)
	for i in 28:
		var mid := 0.5 * (lo + hi)
		if mid * tanh(mid * depth) < k_deep:
			lo = mid
		else:
			hi = mid
	var k := 0.5 * (lo + hi)
	var arg := 2.0 * k * depth
	var n := 1.0 if arg < 0.00001 else (0.0 if arg > 40.0 else arg / sinh(arg))
	var phase := omega / k
	return Vector2(phase, 0.5 * phase * (1.0 + n))


## First crossing of H/h = gamma in the mean depth, metres in z.
## Incident peak-to-trough height is given at z0; local H shoals with H²*cg
## constant up to the crossing. Evaluate on sea-state changes, not rendering
## queries. Gamma=.78 is a first estimate, not a universal breaking law.
## No reflection, alongshore refraction, dissipation or overturning in this estimate.
func breaker_z(period: float, offshore_height: float, gamma: float = 0.78) -> float:
	if _bed.is_empty() or not is_finite(offshore_height) or offshore_height <= 0.0 or not is_finite(gamma) or gamma <= 0.0:
		return NAN
	var depth := _level - _bed[0]
	var group0 := dispersive_speeds(period, depth).y
	if not is_finite(group0) or group0 <= 0.0:
		return NAN
	var last := offshore_height - gamma * depth
	if last >= 0.0:
		return _z0
	for i in range(1, _bed.size()):
		depth = maxf(_level - _bed[i], WET_EPS)
		var group := dispersive_speeds(period, depth).y
		var margin := offshore_height * sqrt(group0 / group) - gamma * depth
		if margin >= 0.0:
			return _z0 + (i - 1 + clampf(-last / (margin - last), 0.0, 1.0)) * _dz
		last = margin
	return NAN


func _swap_buffers() -> void:
	var recyclable_h := _prev_h
	var recyclable_q := _prev_q
	_prev_h = _h
	_prev_q = _q
	_h = _next_h
	_q = _next_q
	_next_h = recyclable_h
	_next_q = recyclable_q


## Grounded approximation of reentry, not another layer of ocean water.
## Transfer available momentum from the wet upstream face to the receiver,
## then apply localized eddy mixing (m²/s) in conservative paired updates.
## transfer_area is incident effective volume per metre of crest (m²) for
## THIS tick; clearing a rejected prepared tick discards the whole exchange.
func stage_reentry(z: float, radius: float, jet_u: float, transfer_area: float,
		eddy_viscosity: float, normal_inflow: float = 0.0) -> bool:
	if not _prepared or not is_finite(z) or not is_finite(radius) or radius <= 0.0 \
			or not is_finite(jet_u) or not is_finite(transfer_area) or transfer_area < 0.0 \
			or not is_finite(eddy_viscosity) or eddy_viscosity < 0.0 or not is_finite(normal_inflow):
		return false
	var center := roundi((z-_z0)/_dz)
	if center < 1 or center >= _bed.size()-1 or _next_h[center] < 0.045:
		return false
	var count := clampi(ceili(radius/_dz),1,10)
	var direction := 1 if jet_u >= 0.0 else -1
	var changed := false
	for i in range(1,count+1):
		var donor := center-direction*i
		var receiver := center+direction*(i-1)
		if donor < 0 or donor >= _bed.size() or receiver < 0 or receiver >= _bed.size():
			continue
		var hd := _next_h[donor]
		var hr := _next_h[receiver]
		if minf(hd,hr) < 0.045:
			continue
		var normal_spread := minf(6.0,maxf(0.0,normal_inflow))*0.32
		var du := maxf(normal_spread,(jet_u-_next_q[receiver]/hr)*direction)
		var weight := 2.0*(count+1-i)/float(count*(count+1))
		var available := maxf(0.0,_next_q[donor]*direction)
		var cfl_margin := CFL_LIMIT-_dt/_dz*(sqrt(GRAVITY*hr)+absf(_next_q[receiver]/hr)) \
			-2.0*_viscosity*_dt/(_dz*_dz)
		var receiver_budget := maxf(0.0,cfl_margin)*(_dz/_dt)*hr*0.42
		# Vertical impact can also drive an opposing pair in initially still
		# water; account for this only when there is measured downwards speed.
		var return_budget := transfer_area/_dz*normal_spread*weight
		var moved := minf(transfer_area/_dz*minf(4.0,du)*weight,minf(available*0.28+return_budget,receiver_budget))
		if moved > 0.0:
			_next_q[donor] -= direction*moved
			_next_q[receiver] += direction*moved
			changed = true
	var mix_strength := minf(0.19,eddy_viscosity*_dt/(_dz*_dz))
	for i in range(maxi(0,center-count),mini(_bed.size()-1,center+count)):
		var h0 := _next_h[i]
		var h1 := _next_h[i+1]
		if mix_strength <= 0.0 or minf(h0,h1) < 0.045:
			continue
		var fade := 1.0-absf(float(i-center)+0.5)/float(count)
		var dq := mix_strength*fade*minf(h0,h1)*(_next_q[i+1]/h1-_next_q[i]/h0)
		_next_q[i] += dq
		_next_q[i+1] -= dq
		changed = changed or absf(dq) > 1e-12
	return changed


## Height-only sampling of the same visible snapshot (not a second model).
func surface_y(z: float) -> float:
	var pos := (z-_z0)/_dz
	if _bed.is_empty() or pos < -0.0000001 or pos > _bed.size()-1+0.0000001:
		return NAN
	var clamped := clampf(pos,0.0,_bed.size()-1)
	var i := mini(floori(clamped),_bed.size()-2)
	return surface_between(i,clamped-i)


## Caller already located the same two cells on this transect's lattice.
func surface_between(i:int,w:float) -> float:
	return Vector2(lerpf(_bed[i],_bed[i+1],w)+lerpf(_h[i],_h[i+1],w),0.0).x
