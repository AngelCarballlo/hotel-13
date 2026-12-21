extends RefCounted
## SI units, global +Y up, body transform origin at its centre of mass.
## Pure hydrostatics and hydrodynamic drag. The caller integrates the wrench;
## never apply gravity a second time, nor use this as a plane or pose constraint.

class Probe:
	var local_center: Vector3
	var radius_y: float
	var displacement_m3: float
	var drag_area_m2: float

	func _init(center: Vector3, vertical_radius_m: float, volume_m3: float, area_m2: float) -> void:
		local_center = center
		radius_y = vertical_radius_m
		displacement_m3 = volume_m3
		drag_area_m2 = area_m2

class Wrench:
	var gravity := Vector3.ZERO
	var buoyancy := Vector3.ZERO
	var viscous_drag := Vector3.ZERO
	var effective_drag := Vector3.ZERO
	var buoyancy_torque := Vector3.ZERO
	var drag_torque := Vector3.ZERO
	var submerged_volume_m3 := 0.0
	var wetted_fraction := 0.0
	var force: Vector3:
		get: return gravity + buoyancy + viscous_drag + effective_drag
	var torque: Vector3:
		get: return buoyancy_torque + drag_torque

var density_kg_m3 := 1025.0
var gravity_m_s2 := 9.81
var dynamic_viscosity_pa_s := 0.00108
var effective_linear_drag_m_s := 0.80
var normal_drag_coefficient := 1.05
var tangent_drag_coefficient := 0.34
var _probes: Array[Probe] = []
var _max_displacement := 0.0

func add_probe(center: Vector3, vertical_radius_m: float, volume_m3: float, area_m2: float) -> void:
	if not center.is_finite() or not is_finite(vertical_radius_m) or not is_finite(volume_m3) or vertical_radius_m <= 0.0 or volume_m3 <= 0.0:
		return
	_probes.append(Probe.new(center, vertical_radius_m, volume_m3, maxf(area_m2, 0.0)))
	_max_displacement += volume_m3

## `sample_layers(point: Vector3, time: float)` returns liquids bottom to top:
## `{bottom_y: float, top_y: float, normal: Vector3, velocity: Vector3}`.
## Use -INF for the bottom of an unbounded bulk; return [] for no water.
## Optional `density_scale` in [0,1] represents aeration, not another surface.
## A curling sheet has its own finite floor AND ceiling. The air below it does
## not float anything; a height by itself is not a valid interval.
func evaluate(body: Transform3D, linear_velocity: Vector3, angular_velocity: Vector3, mass_kg: float, sample_layers: Callable, time: float) -> Wrench:
	var result := Wrench.new()
	var gravity := maxf(gravity_m_s2, 0.0)
	result.gravity = Vector3.DOWN * (gravity * maxf(mass_kg, 0.0))
	if not sample_layers.is_valid() or _probes.is_empty(): return result
	for probe in _probes:
		var arm := body.basis * probe.local_center
		var world := body.origin + arm
		var point_velocity := linear_velocity + angular_velocity.cross(arm)
		var sample: Variant = sample_layers.call(world, time)
		if not sample is Array: continue
		var covered_above := -INF
		for item in sample:
			if not item is Dictionary or not item.has("bottom_y") or not item.has("top_y"): continue
			var upper := float(item.top_y)
			var lower := maxf(float(item.bottom_y), covered_above)
			var density_scale := clampf(float(item.get("density_scale",1.0)), 0.0, 1.0)
			if not is_finite(upper) or lower >= upper or density_scale <= 0.0: continue
			covered_above = upper # A closeout may overlap the bulk; count the union once.
			var wet := _occupancy(upper,world.y,probe.radius_y) - _occupancy(lower,world.y,probe.radius_y)
			if wet <= 0.0: continue
			var volume := probe.displacement_m3 * wet
			var density := maxf(density_kg_m3, 0.0) * density_scale
			var buoy := Vector3.UP * (density * gravity * volume)
			result.submerged_volume_m3 += volume
			result.buoyancy += buoy
			result.buoyancy_torque += arm.cross(buoy)
			var flow: Vector3 = item.get("velocity",Vector3.ZERO)
			var normal: Vector3 = item.get("normal",Vector3.UP)
			var relative := point_velocity - flow
			if not relative.is_finite(): continue
			normal = normal.normalized() if normal.is_finite() and normal.length_squared() > 0.001 else Vector3.UP
			# True viscosity (Stokes-style low-speed approximation) is separate
			# from calibrated wetted/form/radiation resistance. Both do negative
			# work relative to the sampled moving water. No thrust/planing here.
			var viscous := -relative * (6.0 * PI * maxf(dynamic_viscosity_pa_s,0.0) * probe.radius_y * wet * density_scale)
			var normal_v := normal * relative.dot(normal)
			var tangent_v := relative - normal_v
			var linear := maxf(effective_linear_drag_m_s,0.0)
			var resistance_n := linear + 0.5 * maxf(normal_drag_coefficient,0.0) * normal_v.length()
			var resistance_t := 0.25 * linear + 0.5 * maxf(tangent_drag_coefficient,0.0) * tangent_v.length()
			var effective := -(tangent_v * resistance_t + normal_v * resistance_n) * (density * probe.drag_area_m2 * wet)
			result.viscous_drag += viscous
			result.effective_drag += effective
			result.drag_torque += arm.cross(viscous + effective)
	result.wetted_fraction = result.submerged_volume_m3 / _max_displacement
	return result

static func _occupancy(surface_y: float, center_y: float, radius_y: float) -> float:
	# Cumulative volume of a vertical spherical/ellipsoidal cap, normalized
	# by probe volume. Subtract the cap at the lower end of each water layer.
	var h := clampf((surface_y - center_y + radius_y) / (2.0 * radius_y),0.0,1.0)
	return h * h * (3.0 - 2.0 * h)
