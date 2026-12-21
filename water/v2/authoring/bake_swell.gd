extends SceneTree
# Bake the initial conditions only. All subsequent ticks run the live solver.
const Coast := preload("res://water/v2/coastal_state.gd")
func _initialize() -> void:
	var sea := Coast.new()
	if not sea.reset(true):
		quit(1)
		return
	for i in roundi(11.5/sea.step_seconds):
		if not sea.step():
			quit(1)
			return
	var initial := Resource.new()
	initial.set_meta("tick",sea.tick)
	for i in sea.strip_count:
		var surface := PackedFloat64Array()
		var flow := PackedFloat64Array()
		for j in sea.CELLS:
			var face:Vector4 = sea._strips[i].sample(sea.Z0+j*sea.DZ)
			surface.append(face.x)
			flow.append(face.y)
		initial.set_meta("surface_%d"%i,surface)
		initial.set_meta("flow_%d"%i,flow)
	quit(ResourceSaver.save(initial,"res://water/v2/swell.res"))
