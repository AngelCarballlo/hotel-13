extends SceneTree
# Diagnostic in a copy only. Ensure a late invalid transect cannot publish a mixed epoch.
const State := preload("res://water/v2/coastal_state.gd")
func _initialize() -> void:
	var field := State.new()
	if not field.reset():
		printerr("cannot initialize coast")
		quit(2)
		return
	var current := PackedFloat64Array()
	current.resize(State.CELLS)
	current.fill(10000.0)
	var first = field._strips[0]
	var last = field._strips[-1]
	if not last.reset(0.0, PackedFloat64Array(), current):
		printerr("fault fixture could not set an unstable velocity")
		quit(2)
		return
	var before := Vector3i(field.tick, first.tick_count(), last.tick_count())
	var accepted := field.step()
	var after := Vector3i(field.tick, first.tick_count(), last.tick_count())
	print("COAST FAULT injected 10000 m/s in final strip: step accepted=%s (epoch, first, final) %s -> %s" % [accepted, before, after])
	quit(0 if not accepted and before == after else 1)
