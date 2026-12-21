extends SceneTree

const COAST := preload("res://coast/coast.gd")
const BED := preload("res://water/v2/coast_bed.gd")

func _initialize() -> void:
	var coast := COAST.new()
	var probe := Vector2(17.6,-31.0)
	var original: float = coast.sample_ground(probe.x, probe.y)
	if coast.has_method("set_bed_sampler"):
		coast.call("set_bed_sampler", BED.height)
	var new_at_probe: float = coast.sample_ground(probe.x, probe.y)
	var at_datum: float = coast.sample_ground(17.6, 0.0)
	var agrees := absf(new_at_probe - BED.height(probe.x,probe.y)) <= 1e-6
	var changed := absf(original - new_at_probe) > 1.0 and is_zero_approx(at_datum)
	coast.free()
	if agrees and changed:
		print("V2 coast binding: the same bed drives visible sand and collision samples")
	else:
		printerr("new hydro bed not bound to coast mesh/sample entry point")
	quit(0 if agrees and changed else 1)
