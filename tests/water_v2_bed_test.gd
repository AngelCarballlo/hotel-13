extends SceneTree

const BED_PATH := "res://water/v2/coast_bed.gd"

func _initialize() -> void:
	var bed: Script = load(BED_PATH) if ResourceLoader.exists(BED_PATH) else null
	var elevation := func(x: float, z: float) -> float:
		return float(bed.height(x, z)) if bed != null else z * 0.29
	var checks := [
		[is_zero_approx(elevation.call(0.0, 0.0)), "shoreline must remain at chart datum"],
		[absf(elevation.call(-24.0, -32.0) - elevation.call(24.0, -32.0)) > 0.35,
			"the bed must change alongshore to create a peeling break"],
		[elevation.call(0.0, -32.0) > -5.8 and elevation.call(0.0, -32.0) < -3.4,
			"reef must be below water but shallow enough to break a nearshore swell"],
		[elevation.call(0.0, -64.0) < -11.0, "deep boundary must stay wet and outside the surf zone"],
	]
	for x in range(-60, 61):
		for z in range(-100, 0):
			var h: float = elevation.call(float(x), float(z))
			if not is_finite(h) or h >= 0.0 or absf(h - elevation.call(float(x), float(z) + 1.0)) > 0.65:
				printerr("submerged smooth bed violated at ", Vector2i(x, z))
				quit(1)
				return
	var failed := false
	for entry in checks:
		if not entry[0]:
			printerr(entry[1])
			failed = true
	if not failed:
		print("V2 bed: shoreline, lateral peeling, reef depth and 12100 slope/positivity samples")
	quit(1 if failed else 0)
