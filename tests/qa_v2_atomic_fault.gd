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
	current.fill(15000.0)
	var first = field._strips[0]
	var last = field._strips[-1]
	if not last.reset(0.0, PackedFloat64Array(), current):
		printerr("fault fixture could not set an unstable velocity")
		quit(2)
		return
	var before := Vector3i(field.tick, first.tick_count(), last.tick_count())
	var first_h: PackedFloat64Array = first._h.duplicate()
	var first_q: PackedFloat64Array = first._q.duplicate()
	var last_h: PackedFloat64Array = last._h.duplicate()
	var last_q: PackedFloat64Array = last._q.duplicate()
	var accepted := field.step()
	var after := Vector3i(field.tick, first.tick_count(), last.tick_count())
	print("COAST FAULT injected 15000 m/s in final strip: step accepted=%s (epoch, first, final) %s -> %s" % [accepted, before, after])
	var intact: bool = first_h == first._h and first_q == first._q and last_h == last._h and last_q == last._q
	quit(0 if not accepted and before == after and intact else 1)
