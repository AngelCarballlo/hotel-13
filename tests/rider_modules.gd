extends SceneTree
## The two pieces extracted from the rider controller, tested in isolation.

const Bed := preload("res://rider/bed_contact.gd")
const Bulk := preload("res://rider/bulk_probe.gd")

var failures: PackedStringArray = []

func check(condition: bool, detail: String) -> void:
	if not condition:
		failures.append(detail)

func _initialize() -> void:
	# --- seabed contact
	var bed := Bed.new()
	bed.ground = func(_x: float, _z: float) -> float: return 0.0
	bed.resolve(Vector3(0, 3.0, 0), Vector3(1, -2, 0), Basis.IDENTITY)
	check(not bed.contact and bed.impact == 0.0, "far above the bed there is no contact")
	check(bed.position == Vector3(0, 3.0, 0) and bed.velocity == Vector3(1, -2, 0), "no contact leaves state untouched")
	bed.resolve(Vector3(0, -0.10, 0), Vector3(1, -2, 0), Basis.IDENTITY)
	check(bed.contact and bed.position.y > -0.10, "overlap with a flat bed is pushed out")
	check(bed.velocity.y > -2.0 and bed.impact > 0.0, "inward speed is removed and reported")
	check(is_equal_approx(bed.velocity.x, 1.0), "tangential speed on a flat bed is kept")
	check(bed.velocity.y <= 0.0001, "inelastic: no bounce above zero")
	bed.clear()
	check(not bed.contact and bed.impact == 0.0, "clear resets the report")

	# --- bulk water probe
	var bulk := Bulk.new()
	var layers := func(_p: Vector3, _t: float) -> Array:
		return [{"bottom_y": -INF, "top_y": 0.0, "normal": Vector3(0.2, 1.0, 0.0).normalized(), "velocity": Vector3(2, 0, 0), "is_bulk": true}]
	bulk.sampler = layers
	var out: Variant = bulk.sample(Vector3(0, -1.0, 0), 0.0)
	check(out is Array and out.size() == 1, "layers are returned unchanged")
	check(bulk.hit == 1 and is_equal_approx(bulk.depth_weight, 1.0), "a fully submerged probe counts once, with full weight")
	check(bulk.flow_sum.is_equal_approx(Vector3(2, 0, 0)), "flow is weighted by wetness")
	check(bulk.pressure_volume.x > 0.0 and is_zero_approx(bulk.pressure_volume.y), "sloped surface pushes downhill")
	bulk.sample(Vector3(0, 5.0, 0), 0.0)
	check(bulk.hit == 1, "a probe above the water adds nothing")
	bulk.reset()
	check(bulk.hit == 0 and bulk.depth_weight == 0.0 and bulk.pressure_volume == Vector3.ZERO, "reset clears the accumulator")
	bulk.sampler = func(_p: Vector3, _t: float) -> Variant: return null
	check(bulk.sample(Vector3.ZERO, 0.0) == null, "a non-array sample passes straight through")
	bulk.sampler = func(_p: Vector3, _t: float) -> Array: return [{"is_bulk": false}, {"is_bulk": true}, 7]
	bulk.sample(Vector3.ZERO, 0.0)
	check(bulk.hit == 0, "malformed or non-bulk spans are skipped")

	if failures.is_empty():
		print("rider_modules: ok")
		quit(0)
	else:
		for f in failures: printerr("FAIL: ", f)
		quit(1)
