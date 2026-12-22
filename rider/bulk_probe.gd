extends RefCounted
## Accumulates, through the buoyancy solver's own water queries, how much bulk
## water the hull probes touch: contact count, depth weight, mean surface normal,
## mean flow and the lateral pressure that a sloped surface exerts on the hull.
## The solver calls `sample` once per probe; the owner `reset`s before each solve.

## Water lookup `(point, time) -> Array` of layer Dictionaries; set by the owner.
var sampler: Callable
var radius := 0.125
var volume := 0.038

var hit := 0
var depth_weight := 0.0
var normal_sum := Vector3.ZERO
var flow_sum := Vector3.ZERO
var pressure_volume := Vector3.ZERO


func reset() -> void:
	hit = 0
	depth_weight = 0.0
	normal_sum = Vector3.ZERO
	flow_sum = Vector3.ZERO
	pressure_volume = Vector3.ZERO


## Same signature as the solver's `sample_layers`; returns the layers unchanged.
func sample(world_point: Vector3, time: float) -> Variant:
	var layers: Variant = sampler.call(world_point, time)
	if not layers is Array: return layers
	for span in layers:
		if not span is Dictionary or not span.get("is_bulk", false) or not span.has("bottom_y") or not span.has("top_y"): continue
		# Accumulate the granel support through the solver's existing query.
		# The solver separately integrates exact cap volume for ALL wet layers.
		var lo := maxf(world_point.y - radius, float(span.bottom_y))
		var hi := minf(world_point.y + radius, float(span.top_y))
		var wet := clampf((hi - lo) / (2.0 * radius), 0.0, 1.0)
		if wet <= 0.0: continue
		var normal: Vector3 = span.get("normal", Vector3.UP)
		var flow: Vector3 = span.get("velocity", Vector3.ZERO)
		hit += int(wet > 0.055)
		depth_weight += wet
		normal_sum += normal * wet
		flow_sum += flow * wet
		# Approximate lateral Froude–Krylov pressure from p=ρg(η−y).
		# Weight by the actual submerged bulk cap, not by contact or shell
		# height, and limit unresolved gradients at a numerical bore.
		if normal.is_finite() and normal.y > 0.01:
			var a := (lo - (world_point.y - radius)) / (2.0 * radius)
			var b := a + wet
			var cap := b*b*(3.0 - 2.0*b) - a*a*(3.0 - 2.0*a)
			var downhill := (Vector3(normal.x, 0.0, normal.z) / normal.y).limit_length(1.0)
			pressure_volume += downhill * (cap * volume)
		break
	return layers
