extends SceneTree

const Sheet := preload("res://water/v2/breaker.gd")
const Controlled := preload("res://tests/water_v2_breaker.gd")
const DT := 1.0/60.0
var errors := PackedStringArray()

func _initialize()->void: call_deferred("measure")

func measure()->void:
	var input:=Controlled.TravellingFace.new()
	var branch:=Sheet.new()
	root.add_child(branch)
	if not branch.has_signal("reentry") or not branch.has_method("set_contact_medium"):
		printerr("FAIL: no measured first contact, signed wetting distance or physical medium")
		quit(1)
		return
	var viscous:=Sheet.new()
	root.add_child(viscous)
	branch.configure(input.sample,input.hint,-14.0,14.0,1.0)
	viscous.configure(input.sample,input.hint,-14.0,14.0,1.0)
	branch.call("set_contact_medium",1025.0,.012)
	viscous.call("set_contact_medium",1140.0,.08)
	viscous.set_bed_sampler(func(x:float,z:float)->float:return input.sample(x,z).w)
	var events:Array[Dictionary]=[]
	var viscous_events:Array[Dictionary]=[]
	record(branch,input,events)
	record(viscous,input,viscous_events)
	var successful_touch_vertices:=0
	var on_bulk_error:=0.0
	var first_collar:=0
	var gap_samples:=0
	var ghost_samples:=0
	var last_size:=0
	for f in range(1,270):
		input.time=f*DT
		branch.advance(DT,input.time)
		viscous.advance(DT,input.time)
		for j in range(last_size,events.size()):
			var touch:=events[j]
			var tip:Vector3=branch.breaker_point(touch.point.x,1.0)
			var face:Vector4=input.sample(tip.x,tip.z)
			var delta:=tip.y-face.x
			if delta<=.004 and delta>-.045 and absf(tip.z-touch.point.z)<.06:
				successful_touch_vertices+=1
			on_bulk_error=maxf(on_bulk_error,absf(touch.point.y-input.sample(touch.point.x,touch.point.z).x))
			var near:Vector3=branch.breaker_point(touch.point.x,.95)
			var farther:Vector3=branch.breaker_point(touch.point.x,.90)
			var near_gap:float=near.y-input.sample(near.x,near.z).x
			var farther_gap:float=farther.y-input.sample(farther.x,farther.z).x
			if near_gap>=-.015 and near_gap<.115 and farther_gap>near_gap+.045:
				first_collar+=1
			var map:=packed_contact_at_tip(branch,touch.point.x)
			check(absf(map.x-delta)<.003 and absf(map.y-face.z)<.003,
				"Optical weld distance/depth is not the measured signed liquid interface")
		last_size=events.size()
		if f%17==0:
			var scene_mesh:Mesh=branch.get_child(0).mesh
			if scene_mesh.get_surface_count()==0:continue
			var a:Array=scene_mesh.surface_get_arrays(0)
			for j in range(0,a[Mesh.ARRAY_VERTEX].size(),7):
				var q:Color=a[Mesh.ARRAY_COLOR][j]
				if q.a<.75 or q.b<.15 or q.g<.10:continue
				var p:Vector3=a[Mesh.ARRAY_VERTEX][j]
				var base:Vector4=input.sample(p.x,p.z)
				var signed_gap:=p.y-base.x
				if signed_gap<.0 or signed_gap>.64:continue
				gap_samples+=1
				var sample:Vector2=a[Mesh.ARRAY_TEX_UV][j]
				if absf(sample.x-signed_gap)>.005 or absf(sample.y-base.z)>.008:
					ghost_samples+=1
	var first_by_x:Dictionary={}
	var last_by_x:Dictionary={}
	var first_t:=INF
	var last_t:=-INF
	var min_z:=INF
	var max_z:=-INF
	var min_impulse:=INF
	var max_impulse:=0.0
	var repeated:=0
	for record_now in events:
		var x:=int(roundf(record_now.point.x))
		if not first_by_x.has(x):first_by_x[x]=record_now
		if last_by_x.has(x) and record_now.t-last_by_x[x]<.145:repeated+=1
		last_by_x[x]=record_now.t
		first_t=minf(first_t,record_now.t);last_t=maxf(last_t,record_now.t)
		min_z=minf(min_z,record_now.point.z);max_z=maxf(max_z,record_now.point.z)
		min_impulse=minf(min_impulse,record_now.impulse);max_impulse=maxf(max_impulse,record_now.impulse)
		check(record_now.velocity.is_finite() and record_now.velocity.y<-.12 and record_now.age>.08
			and record_now.impulse>0.0 and record_now.impulse<140.0,
			"Aerial or unbounded touchdown reported as liquid impact")
	check(events.size()>=5 and first_by_x.size()>=4 and successful_touch_vertices==events.size(),
		"First reentry does not embed the real mesh tip in its physical receiving water")
	check(gap_samples>=24 and ghost_samples==0,
		"Close film still shades as detached because physical distance is missing (%d / %d otherwise wet vertices)"%[ghost_samples,gap_samples])
	check(first_collar>=ceili(.65*events.size()),"Falling edge still meets bulk at a sharp sampled angle without a measured wet collar")
	check(on_bulk_error<.006 and repeated==0,
		"Contact point does not match receiving water, or duplicate impulsive contacts in one episode")
	check(last_t-first_t>.15 and max_z-min_z>.28,
		"Touchdown collapses as a synchronized straight line instead of travelling across the bathymetry")
	var viscosity_matches:=0
	for witness in viscous_events:
		var x:=int(roundf(witness.point.x))
		if not first_by_x.has(x):continue
		var reference:Dictionary=first_by_x[x]
		if absf(witness.t-reference.t)<.002:
			check(reference.point.distance_to(witness.point)<.003 and reference.velocity.distance_to(witness.velocity)<.003,
				"Density/eddy viscosity alter gravity flight before reentry")
			if witness.spread>reference.spread+.05 and witness.impulse>reference.impulse:
				viscosity_matches+=1
	check(viscosity_matches>=3,"Viscosity and density do not affect bounded wet impact separately")
	print("V2 reentry: %d contacts, %.3f..%.3fs, %.3fm span along z (%d contiguous wavelength stations), %.3f..%.3f Ns; medium pairs=%d, visible/collision error %.5fm; %s"
		%[events.size(),first_t,last_t,max_z-min_z,first_by_x.size(),min_impulse,max_impulse,viscosity_matches,on_bulk_error,"PASS" if errors.is_empty() else "FAIL"])
	for message in errors:printerr(message)
	branch.free();viscous.free()
	quit(0 if errors.is_empty() else 1)

func packed_contact_at_tip(stage:Node3D,x:float)->Vector2:
	var mesh:Mesh=stage.get_child(0).mesh
	if mesh.get_surface_count()==0:return Vector2(INF,INF)
	var a:=mesh.surface_get_arrays(0)
	for j in a[Mesh.ARRAY_VERTEX].size():
		if absf(a[Mesh.ARRAY_VERTEX][j].x-x)<.0002 and a[Mesh.ARRAY_COLOR][j].a>.75 and a[Mesh.ARRAY_COLOR][j].b>.999:
			return a[Mesh.ARRAY_TEX_UV][j]
	return Vector2(INF,INF)

func record(stage:Node3D,source:RefCounted,events:Array[Dictionary])->void:
	stage.connect("reentry",func(point:Vector3,velocity:Vector3,spread:float,impulse:float,age:float)->void:
		events.append({"point":point,"velocity":velocity,"spread":spread,"impulse":impulse,"age":age,"t":source.time}))

func check(ok:bool,why:String)->void:
	if not ok and errors.size()<20:errors.append(why)
