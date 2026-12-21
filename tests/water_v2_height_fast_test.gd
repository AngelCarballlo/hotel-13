extends SceneTree
const S:=preload("res://water/v2/coastal_state.gd")
func _initialize()->void:
	var f:=S.new()
	if not f.has_method("surface_at"):
		printerr("missing height-only path for the real breaking sheet")
		quit(1)
		return
	if not f.reset():
		quit(2)
		return
	var diff:=0.0
	for tick in 1190:
		if not f.step():
			quit(2)
			return
		if tick%97 != 0:
			continue
		for i in range(-20,21,2):
			for j in range(-48,12):
				var x:=4.0*i+.8
				var z:=1.5*j+.22
				diff=maxf(diff,absf(f.face_at(x,z).x-f.surface_at(x,z)))
	print("height-only field / full sampling delta %.10f m" % diff)
	quit(0 if diff < 2e-6 else 1)
