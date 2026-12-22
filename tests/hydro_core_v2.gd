extends SceneTree
# Run from the project: godot --headless --path . --script res://tests/hydro_core_v2.gd
const CORE := "res://water/v2/hydro_core.gd"
const G := 9.81
const DT := 1.0 / 120.0
const DX := 0.25
var _core: Script
var _checks := 0
var _failures := 0


func _initialize() -> void:
	if not ResourceLoader.exists(CORE):
		printerr("FAIL: no cross-shore water solver at ", CORE)
		quit(1)
		return
	_core = load(CORE)
	_balance()
	_celerity()
	_dissipation()
	_runup()
	_replay()
	_breaking()
	_guards()
	print("HYDRO V2: ", _checks, " checks, ", _failures, " failed")
	quit(1 if _failures else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: ", message)


func _grid(count: int, generator: Callable) -> PackedFloat64Array:
	var values := PackedFloat64Array()
	values.resize(count)
	for i in count:
		values[i] = generator.call(i)
	return values


func _advance(core: RefCounted, count: int) -> bool:
	for i in count:
		if not core.step():
			_check(false, "CFL rejected ordinary wave at step " + str(i))
			return false
	return true


func _balance() -> void:
	var core = _core.new()
	var z0 := -28.0
	var bottom := _grid(177, func (i: int) -> float:
		var z := z0 + i * DX
		return z * (0.13 if z < 0.0 else 0.06) + 0.22 * exp(-pow((z + 11.0) / 3.0, 2.0)))
	_check(core.setup(bottom, z0, DX), "set up irregular wet/dry beach")
	_check(core.reset(0.13), "rest at nonzero tide")
	if not _advance(core, 1200):
		return
	var surface_error := 0.0
	var current_error := 0.0
	var depth_error := 0.0
	for i in bottom.size():
		var a: Vector4 = core.sample(z0 + i * DX)
		if bottom[i] < 0.13:
			surface_error = maxf(surface_error, absf(a.x - 0.13))
		current_error = maxf(current_error, absf(a.y))
		depth_error = maxf(depth_error, absf(a.z - maxf(0.0, 0.13 - bottom[i])))
	_check(surface_error < 0.000002 and current_error < 0.000002 and depth_error < 0.000002,
		"flat free surface and still water survive ten seconds over slope, bar and dry beach")
	print("REST: max surface drift ", surface_error, " m, current ", current_error, " m/s")


func _celerity() -> void:
	for depth: float in [1.0, 4.0]:
		var core = _core.new()
		var z0 := -50.0
		var bottom := _grid(241, func (_i: int) -> float: return -depth)
		var pulse := _grid(bottom.size(), func (i: int) -> float:
			return 0.012 * exp(-pow((z0 + i * DX + 32.0) / 2.0, 2.0)))
		var currents := _grid(bottom.size(), func (i: int) -> float: return pulse[i] * sqrt(G / depth))
		_check(core.setup(bottom, z0, DX, DT, 0.0, 0.0) and core.reset(0.0, pulse, currents),
			"initialize right-going shallow pulse")
		if not _advance(core, 240):
			return
		var mass := 0.0
		var moment := 0.0
		for i in bottom.size():
			var z := z0 + i * DX
			var weight := maxf(0.0, core.sample(z).x)
			moment += weight * z
			mass += weight
		var measured := (moment / maxf(mass, 1e-12) + 32.0) / 2.0
		_check(absf(measured - sqrt(G * depth)) < 0.11, "pulse travels at shallow-water gravity-wave speed")
		var initial_volume := 0.0
		var final_volume := 0.0
		for i in bottom.size():
			initial_volume += pulse[i] * DX
			final_volume += core.sample(z0 + i * DX).x * DX
		_check(absf(initial_volume - final_volume) < 0.00002,
			"water volume is conserved while the pulse is far from both boundaries")
		print("SPEED: depth ", depth, " m, ", measured, " vs ", sqrt(G * depth), " m/s")
	var deep: Vector2 = _core.new().dispersive_speeds(8.0, 150.0)
	var shallow: Vector2 = _core.new().dispersive_speeds(24.0, 1.0)
	_check(absf(deep.x - 12.49) < 0.02 and absf(deep.y - 6.245) < 0.02,
		"in deep water phase outruns the wave envelope two to one")
	_check(absf(shallow.x - 3.132) < 0.01 and absf(shallow.y - 3.132) < 0.02,
		"long phase and envelope speeds both tend to sqrt(gh) in shallows")


func _dissipation() -> void:
	var z0 := -38.0
	var bottom := _grid(273, func (_i: int) -> float: return -1.6)
	var currents := _grid(bottom.size(), func (i: int) -> float:
		var z := z0 + i * DX
		return 0.8 * sin(TAU * z / 4.0) * exp(-pow(z / 8.0, 2.0)))
	var energy := PackedFloat64Array()
	for params: Vector2 in [Vector2.ZERO, Vector2(0.16, 0.0), Vector2(0.0, 0.25)]:
		var core = _core.new()
		_check(core.setup(bottom, z0, DX, DT, params.x, params.y) and core.reset(0.0, PackedFloat64Array(), currents),
			"initialize dissipation comparison with identical water and currents")
		if not _advance(core, 84):
			return
		var e := 0.0
		for i in bottom.size():
			var s: Vector4 = core.sample(z0 + i * DX)
			e += 0.5 * (s.z * s.y * s.y + G * s.x * s.x) * DX
		energy.append(e)
	_check(energy[1] > 0.0 and energy[1] < 0.9 * energy[0], "eddy viscosity dissipates short current gradients")
	_check(energy[2] > 0.0 and energy[2] < 0.99 * energy[0], "quadratic bed drag dissipates current energy")
	print("DISSIPATION: relative energy viscosity ", energy[1] / energy[0], ", bottom drag ", energy[2] / energy[0])


func _runup() -> void:
	var core = _core.new()
	var z0 := -28.0
	var bottom := _grid(177, func (i: int) -> float:
		var z := z0 + i * DX
		return z * (0.10 if z < 0.0 else 0.065))
	var pulse := _grid(bottom.size(), func (i: int) -> float:
		var z := z0 + i * DX
		return 0.31 * exp(-pow((z + 10.0) / 2.0, 2.0)) if z < -2.0 else 0.0)
	var currents := _grid(bottom.size(), func (i: int) -> float:
		return pulse[i] * sqrt(G / maxf(0.2, -bottom[i])))
	_check(core.setup(bottom, z0, DX) and core.reset(0.0, pulse, currents), "initialize run-up on dry land")
	_check(core.sample(0.75).z == 0.0 and core.sample(0.75).x == core.sample(0.75).w,
		"dry beach reports no water column")
	var flooded := 0.0
	var retreat := 0.0
	for tick in 2160:
		if not core.step():
			_check(false, "ordinary run-up step rejected at tick " + str(tick))
			return
		var s: Vector4 = core.sample(0.75)
		if flooded > 0.012:
			retreat = minf(retreat, s.y)
		flooded = maxf(flooded, s.z)
	_check(flooded > 0.012 and core.sample(0.75).z < 0.008 and retreat < -0.02,
		"pulse runs onto dry sand, reverses and recedes to a sub-centimetre wet film")
	_check(core.sample(9.0).z == 0.0, "dry higher beach never receives a submerged column")
	print("RUN-UP: max local depth ", flooded, " m, return flow ", retreat, " m/s, residual ", core.sample(0.75).z, " m")


func _drive(core: RefCounted, tick: int) -> bool:
	var eta := 0.10 * sin(TAU * float(tick) / 473.0) * smoothstep(0.0, 100.0, float(tick))
	return core.step(eta, eta * sqrt(G / 2.5))


func _replay() -> void:
	var a = _core.new()
	var b = _core.new()
	var bottom := _grid(177, func (i: int) -> float: return maxf(-2.5, (i - 112.0) * DX * 0.065))
	_check(a.setup(bottom, -28.0, DX) and b.setup(bottom, -28.0, DX), "setup same world in two replays")
	for i in 560:
		if not _drive(a, i):
			_check(false, "realistic offshore incoming characteristic was rejected")
			return
	var count := 0
	var frame := 0
	while count < 560:
		for j in mini([1, 4, 0, 2, 3][frame % 5], 560 - count):
			if not _drive(b, count):
				_check(false, "batched replay rejected a fixed tick")
				return
			count += 1
		frame += 1
	var equal: bool = a.tick_count() == 560 and b.tick_count() == 560
	for i in bottom.size():
		var z := -28.0 + i * DX
		equal = equal and a.sample(z) == b.sample(z)
	_check(equal, "fixed tick replays identically across different frame batchings")
	_check(absf(a.sample(-24.0).x) > 0.02, "offshore forcing creates measurable inland water motion")


func _breaking() -> void:
	var c = _core.new()
	var d = _core.new()
	var z0 := -50.0
	var steep := _grid(289, func (i: int) -> float: return (z0 + i * DX) * 0.16)
	var gentle := _grid(289, func (i: int) -> float: return (z0 + i * DX) * 0.08)
	_check(c.setup(steep, z0, DX) and d.setup(gentle, z0, DX), "setup distinct onset bathymetries")
	var onset_steep: float = c.breaker_z(8.0, 0.92)
	var onset_gentle: float = d.breaker_z(8.0, 0.92)
	var onset_larger: float = c.breaker_z(8.0, 1.34)
	_check(is_finite(onset_steep) and is_finite(onset_gentle) and onset_gentle < onset_steep - 5.0,
		"depth-limited onset moves seaward over a shallower approach")
	_check(onset_larger < onset_steep - 2.0, "larger incident waves cross the limit sooner")
	_check(d.setup(_grid(128, func (_i: int) -> float: return -4.0), z0, DX), "setup flat deep bed")
	_check(is_nan(d.breaker_z(8.0, 0.92)) and is_nan(d.breaker_z(0.0, 0.92)),
		"no invented breaker on an entirely too-deep bed or from an invalid period")
	print("ONSET: steep ", onset_steep, " m, gentler ", onset_gentle, " m, larger wave ", onset_larger, " m")


func _guards() -> void:
	var core = _core.new()
	var bed := PackedFloat64Array([-2.0, -2.0, -1.0, 0.0])
	_check(not core.setup(bed, -1.0, -1.0), "negative cell spacing is rejected")
	_check(core.setup(bed, -1.0, DX), "setup valid transect")
	_check(not core.reset(0.0, PackedFloat64Array([0.0])), "truncated initial state must not mutate the domain")
	var before: Vector4 = core.sample(-1.0)
	_check(not core.reset(0.0, PackedFloat64Array([0.0, NAN, 0.0, 0.0])) and core.sample(-1.0) == before,
		"non-finite initial offsets leave state unchanged")
	_check(not core.step(INF, 0.0) and core.tick_count() == 0, "non-finite boundary rejected")
	_check(not core.step(20.0, 15000.0) and before == core.sample(-1.0) and core.tick_count() == 0,
		"forcing that fails even the smallest CFL substep leaves tick and visible state untouched")
	_check(core.step() and core.tick_count() == 1, "can step safely after rejecting malformed forcing")
	_check(core.reset(0.0) and not core._prepare_single(20.0, 150.0),
		"recoverable forcing is unsafe at the full tick")
	_check(core.step(20.0, 150.0) and core.tick_count() == 1,
		"safe CFL subdivision publishes one full tick, not an intermediate state")
	_check(is_nan(core.sample(-9.0).x), "out-of-domain request cannot silently invent a water level")
