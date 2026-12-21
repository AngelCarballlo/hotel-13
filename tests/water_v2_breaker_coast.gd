extends SceneTree
## Acceptance on the assembled physical coast; requires the companion hydro
## sources (no legacy WaveField, no seeded crest, no rider attached to a rail).
const FIELD := "res://water/v2/coastal_state.gd"
const BREAKER := preload("res://water/v2/breaker.gd")
const DT := 1.0/120.0
var errors := PackedStringArray()
var joules := 0.0
var reentry_events:Array[Vector4]=[]
var latest_contact_t:=0.0

func _initialize()->void: call_deferred("measure")

func check(ok:bool, message:String)->void:
	if not ok: errors.append(message)

func measure()->void:
	if not ResourceLoader.exists(FIELD):
		printerr("This gate needs water/v2/coastal_state.gd and its current HydroCore assembly")
		quit(2)
		return
	var source:RefCounted=load(FIELD).new()
	if not source.reset():
		printerr("Cannot initialise physical coast")
		quit(2)
		return
	var sheet:=BREAKER.new()
	root.add_child(sheet)
	sheet.configure(source.face_at,source.break_hint,-66.0,66.0,1.35)
	if source.has_method("surface_at"):sheet.set_surface_sampler(source.surface_at)
	sheet.reentry.connect(func(p:Vector3,v:Vector3,spread:float,impulse:float,age:float)->void:
		var water:Vector4=source.face_at(p.x,p.z)
		check(absf(p.y-water.x)<.004 and v.y<-.12 and spread>.2 and age>.08 and impulse>0.0,
			"Real coast reports a dry or physically invalid touchdown")
		reentry_events.append(Vector4(p.x,p.z,impulse,latest_contact_t)))
	sheet.breaking_sample.connect(func(_p:Vector3,_v:Vector3,energy:float)->void:joules+=energy)
	var max_room:=0.0
	var current_lane:=0
	var best_lane:=0
	var first_open:=-1.0
	var biggest_return:=0.0
	var room_at_reef_peak:=0.0
	var weld_at_start:=-INF
	var weld_at_end:=-INF
	var simulated:=true
	for f in range(1,3625):
		if not source.step():
			simulated=false
			break
		if f%2:continue
		var t:=float(f)*DT
		latest_contact_t=t
		sheet.advance(2.0*DT,t)
		if f==480:
			check(sheet.get_child(0).mesh.get_surface_count()==0 and joules==0.0,"Premature foam/roof before the measured swell reaches the reef")
		if f<2940 or f>3264:continue
		var anchor:Vector3=sheet.breaker_point(0.0,0.0)
		var max_front:=-INF
		for j in range(21):max_front=maxf(max_front,sheet.breaker_point(0.0,float(j)/20.0).z)
		var tip:Vector3=sheet.breaker_point(0.0,1.0)
		var turn:=max_front-tip.z
		biggest_return=maxf(biggest_return,turn)
		var best:=Vector3.ZERO
		for j in range(26):
			var z:=anchor.z+.32+float(j)*.1
			var room:=sheet.tube_clearance(0.0,z)
			if room>best.y:best=Vector3(0,room,z)
		max_room=maxf(max_room,best.y)
		if best.y>1.75 and turn>.10:
			var ground:Vector4=source.face_at(best.x,best.z)
			var chest:=Vector3(best.x,ground.x+1.50,best.z)
			if not sheet.shell_contact(chest,t,.105):
				if first_open<0: first_open=t
				current_lane+=1
				best_lane=maxi(best_lane,current_lane)
			else:current_lane=0
		else:current_lane=0
		if f==3060: weld_at_start=anchor.z
		if f==3204: weld_at_end=anchor.z
		if f==3132:
			room_at_reef_peak=best.y
			var floor:Vector4=source.face_at(0.0,best.z)
			var chest:=Vector3(0.0,floor.x+1.50,best.z)
			var layers:=sheet.fluid_segments(chest,t)
			check(layers.size()>=2 and layers[0].is_bulk and not layers[1].is_bulk and layers[1].bottom_y>chest.y+.35,
				"Roof injects a fake height floor into the rideable gap")
			var roof:=sheet.roof_at(0.0,best.z,t)
			check(absf(roof-ray_to_visible_mesh(sheet,chest))<.025 and sheet.shell_contact(Vector3(0.0,roof,best.z),t,.08),
				"Visible membrane and rider collision/clearance disagree")
			check(sheet.roof_at(0.0,best.z+7.0,t)==INF,"The open front is closed by a fake wall")
	check(simulated,"A configured authoritative hydrodynamic substep failed")
	check(weld_at_end>weld_at_start+4.0,"The breaking crest did not advance naturally toward shore")
	check(biggest_return>.18 and room_at_reef_peak>=2.55 and max_room>=2.65 and best_lane>=35,
		"No real return or sustained person-sized hollow on the original physical reef")
	check(joules>0.0 and sheet.breaker_strength(0.0)<.07,"No physical dissipation or retained central roof after closeout")
	var min_impulse:=INF
	var max_impulse:=0.0
	var min_z:=INF
	var max_z:=-INF
	for e in reentry_events:
		min_impulse=minf(min_impulse,e.z);max_impulse=maxf(max_impulse,e.z)
		min_z=minf(min_z,e.y);max_z=maxf(max_z,e.y)
	check(reentry_events.size()>4 and max_z-min_z>.6,
		"No moving measured touchdown events on the actual physical coast")
	if not reentry_events.is_empty():
		print("V2 original coast touchdown: %d positive events, %.4f..%.4f N s, front travels %.3fm, first=%s"
			%[reentry_events.size(),min_impulse,max_impulse,max_z-min_z,str(reentry_events[0])])
	print("V2 original coast: opening %.3fs; %.3fs continuous geometry; max air %.3fm, max turn %.3fm, actual forward travel %.3fm; %s"
		%[first_open,2.0*DT*best_lane,max_room,biggest_return,weld_at_end-weld_at_start,"PASS" if errors.is_empty() else "FAIL"])
	for error in errors:printerr(error)
	sheet.free()
	quit(0 if errors.is_empty() else 1)

func ray_to_visible_mesh(sheet:Node3D,p:Vector3)->float:
	var roof:=INF
	var renderer:MeshInstance3D=sheet.get_child(0)
	if renderer.mesh.get_surface_count()==0:return roof
	var arrays:=renderer.mesh.surface_get_arrays(0)
	var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	for j in range(0,indices.size(),3):
		var hit:Variant=Geometry3D.ray_intersects_triangle(p,Vector3.UP,vertices[indices[j]],vertices[indices[j+1]],vertices[indices[j+2]])
		if hit!=null:roof=minf(roof,Vector3(hit).y)
	return roof
