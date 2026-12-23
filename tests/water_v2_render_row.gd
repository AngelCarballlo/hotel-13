extends SceneTree

const State := preload("res://water/v2/coastal_state.gd")
const Bed := preload("res://water/v2/coast_bed.gd")

func _initialize() -> void:
	var field := State.new()
	if not field.has_method("render_row"):
		printerr("renderer cannot sample a shared physical row yet")
		quit(1)
		return
	if not field.reset():
		quit(2)
		return
	for i in 690:
		if not field.step():
			quit(2)
			return
	var xs := PackedFloat64Array([-200.0,-71.7,-23.9,-2.5,0.0,12.4,48.8,73.5,335.0])
	var worst := 0.0
	for z in [-500.0,-70.0,-68.0,-67.3,-32.75,-1.2,0.0,2.4,16.0,29.0]:
		var cached := PackedFloat64Array([99.0])
		for x in xs:
			cached.append(Bed.height(x,z))
		var row: PackedVector2Array = field.call("render_row",xs,z,cached,1)
		var lazy: PackedVector2Array = field.call("render_row",xs,z,PackedFloat64Array(),0)
		if row.size()!=xs.size() or lazy.size()!=xs.size():
			quit(1)
			return
		for i in xs.size():
			var s := field.face_at(xs[i],z)
			worst = maxf(worst,row[i].distance_to(Vector2(s.x,s.z)))
			worst = maxf(worst,row[i].distance_to(lazy[i]))
	# The batch path must preserve the float32 point-sampled height and depth,
	# including tides beyond the opening set and both ends of a packet.
	field.plunge = preload("res://water/v2/plunging_wave.gd").new()
	var zs := PackedFloat64Array([-730., -419., -242., -149., -120., -68., -38., -9., -3., 12., 20.])
	var beds := PackedFloat64Array()
	for z in zs:
		for x in xs: beds.append(Bed.height(x,z))
	var atlas := PackedVector2Array()
	atlas.resize(beds.size())
	for wide in [false,true]:
		field.plunge.whole_sea = wide
		for seconds in [2.,19.,60.,270.]:
			field.plunge.origin = field.tick * field.step_seconds - seconds
			if not field.render_atlas_into(xs,zs,beds,atlas):
				quit(1)
				return
			for iz in zs.size():
				var expected := field.render_row(xs,zs[iz],beds,iz*xs.size())
				for ix in xs.size():
					if atlas[iz*xs.size()+ix]!=expected[ix]:
						printerr("Atlas/row mismatch x=",xs[ix]," z=",zs[iz]," age=",seconds)
						quit(1)
						return
	print("V2 row matches gameplay point sampling; max error=",worst)
	quit(0 if worst < 0.00005 else 1)
