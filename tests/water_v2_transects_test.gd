extends SceneTree

const PATH := "res://water/v2/coastal_state.gd"

func _initialize() -> void:
	var script: Script = load(PATH) if ResourceLoader.exists(PATH) else null
	if script == null:
		printerr("new coastal field is not assembled")
		quit(1)
		return
	var f: RefCounted = script.new()
	if not f.reset():
		printerr("cannot initialize the coastal transects")
		quit(1)
		return
	var prev: Vector4 = f.face_at(0.0, -32.0)
	var max_y := -INF
	var min_y := INF
	var worst_boundary := 0.0
	for i in 1440:
		if not f.step():
			printerr("unstable coastal tick ",i)
			quit(1)
			return
		var face: Vector4 = f.face_at(0.0,-32.0)
		if i >= 720:
			max_y = maxf(max_y,face.x)
			min_y = minf(min_y,face.x)
		if i % 20 == 0:
			var a: Vector4 = f.face_at(0.0,-68.0001)
			var b: Vector4 = f.face_at(0.0,-67.9999)
			worst_boundary = maxf(worst_boundary,absf(a.x-b.x))
	var left: float = f.break_hint(-24.0)
	var right: float = f.break_hint(24.0)
	var dry: Vector4 = f.face_at(12.0,30.0)
	var state: Vector4 = f.face_at(9.0,-32.0)
	if not f.reset():
		printerr("cannot rewind coastal transects")
		quit(1)
		return
	var ok: bool = f.face_at(0.0,-32.0).is_equal_approx(prev)
	for i in 1440:
		ok = f.step() and ok
	ok = ok and f.face_at(9.0,-32.0).is_equal_approx(state)
	ok = ok and max_y-min_y > 0.5 and worst_boundary < 0.005
	ok = ok and absf(left-right)>0.75 and is_zero_approx(dry.z)
	print("Coastal field: propagated %.3f m, max boundary jump %.6f m, break at %.2f / %.2f m, deterministic %s." % [max_y-min_y, worst_boundary, left, right, ok])
	quit(0 if ok else 1)
