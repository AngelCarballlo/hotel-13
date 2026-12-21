extends SceneTree
## For the breaker only. This controlled travelling input is not the production
## wave solver; the gate must react to the measured face, depths and velocity.
const DT := 1.0/60.0
const URL := "res://water/v2/breaker.gd"
var failures: PackedStringArray = []
var checks := 0
var radiated := 0.0
var hits := 0

class TravellingFace:
	var time := 0.0
	var additional_depth := 0.0
	var flow_sign := 1.0
	var height_scale := 1.0
	var floor_scale := 1.0
	var sample_count := 0
	var hint_count := 0
	func peak_z(x:float) -> float:
		return -36.0 + 4.7*time - .41*x
	func sample(x:float,z:float) -> Vector4:
		sample_count+=1
		var d := z-peak_z(x)
		var span := 5.9 if d<0.0 else 3.6
		var valley := (d-5.4)/2.45
		var build := .64+.36*smoothstep(-39.0,-32.0,peak_z(x))
		var spent := 1.0-smoothstep(-24.6,-18.0,peak_z(x))
		var eta := (2.43*exp(-pow(d/span,2.0))-1.73*exp(-valley*valley))*height_scale*build*spent
		var depth := (4.39+.079*x+.11*maxf(0.0,x-3.0)+.025*(-z-32.0))*floor_scale+additional_depth
		var flow := flow_sign*3.1*exp(-pow(d/4.7,2.0))*height_scale*build*spent
		return Vector4(eta,flow,maxf(.0,depth+eta),-depth)
	func hint(x:float) -> float:
		hint_count+=1
		return -33.0+.05*x

func _initialize() -> void: call_deferred("run")

func check(ok:bool,why:String) -> void:
	checks+=1
	if not ok and failures.size()<16: failures.append(why)

func run() -> void:
	check(ResourceLoader.exists(URL),"No water/v2/breaker.gd: measured crests have no true navigable breaking volume")
	if not failures.is_empty():
		finish()
		return
	var script:Script=load(URL)
	var series:=TravellingFace.new()
	var stage:Node3D=script.new()
	root.add_child(stage)
	stage.configure(series.sample,series.hint,-14.0,14.0,1.0,9.81)
	stage.breaking_sample.connect(func(pos:Vector3,flow:Vector3,joules:float)->void:
		if pos.is_finite() and flow.is_finite() and joules>0.0:
			radiated+=joules
			hits+=1
		else:
			check(false,"Nonphysical signal from breaking crest"))
	var last_strength:=0.0
	var first_west:=-1.0
	var first_east:=-1.0
	var run_now:=0
	var run_best:=0
	var best_clearance:=0.0
	var largest_jump:=0.0
	var verified_volume:=false
	var mesh_difference:=0.0
	var physical_reentry:=false
	var active_upload:=2147483647
	var border_strength:=0.0
	series.hint_count=0
	for k in range(1,270):
		var t:=float(k)*DT
		series.time=t
		stage.advance(DT,t)
		var strength:float=stage.breaker_strength(-3.0)
		var sheet:Mesh=stage.get_child(0).mesh
		if sheet.get_surface_count()>0:active_upload=mini(active_upload,sheet.surface_get_array_len(0))
		border_strength=maxf(border_strength,maxf(stage.breaker_strength(-14.0),stage.breaker_strength(14.0)))
		largest_jump=maxf(largest_jump,absf(strength-last_strength))
		last_strength=strength
		if first_west<0.0 and stage.breaker_strength(-9.0)>.40: first_west=t
		if first_east<0.0 and stage.breaker_strength(4.0)>.40: first_east=t
		if strength>.48:
			var weld:Vector3=stage.breaker_point(-3.0,0.0)
			check(absf(weld.y-series.sample(weld.x,weld.z).x)<.024,"Crown detached from the measured water surface")
			var nose_z:=-INF
			for j in range(19):
				nose_z=maxf(nose_z,stage.breaker_point(-3.0,float(j)/18.0).z)
			var tip:Vector3=stage.breaker_point(-3.0,1.0)
			if nose_z>tip.z+.11: physical_reentry=true
			# Probe rider-sized dry air at fixed x and at the same local track on
			# the face; this is a geometric acceptance, not a rider on rails.
			for z_offset in [1.12,1.43,1.74,2.03]:
				var z:float=weld.z+z_offset
				var room:float=stage.tube_clearance(-3.0,z)
				best_clearance=maxf(best_clearance,room)
				if room<1.78 or not physical_reentry or verified_volume:continue
				var floor_y:=float(series.sample(-3.0,z).x)
				var chest:=Vector3(-3.0,floor_y+1.50,z)
				var roof:float=stage.roof_at(-3.0,z)
				var liquid:Array=stage.fluid_segments(chest,t)
				check(liquid.size()>=2 and absf(liquid[0].top_y-floor_y)<.01 and liquid[1].bottom_y>chest.y+.20,
					"Submerged roof or fictitious liquid fills clear air between deck and real sheet")
				check(not stage.shell_contact(chest,t,.115) and stage.shell_contact(Vector3(-3,roof,z),t,.08),
					"Separate shell query either traps the rider or lets it through the real lip")
				var raster:=first_mesh_ceiling(stage,chest)
				mesh_difference=absf(raster-roof)
				check(raster!=INF and mesh_difference<.028,"Visible roof and liquid/collision query disagree by %.3fm"%mesh_difference)
				var base_normal:=Vector3(series.sample(weld.x-.20,weld.z).x-series.sample(weld.x+.20,weld.z).x,
					.4,series.sample(weld.x,weld.z-.20).x-series.sample(weld.x,weld.z+.20).x).normalized()
				check(first_weld_normal(stage,weld.x).dot(base_normal)>.94,
					"Exterior weld has a hard lighting normal seam against the same physical face")
				check(stage.tube_clearance(13.0,z)==0.0 and stage.tube_clearance(-3.0,z+8.0)==0.0,
					"No physical entrance/exit toward the deep shoulder or open face")
				verified_volume=true
		if t>=.5 and t<3.0:
			var x:=lerpf(-9.6,4.0,(t-.5)/2.5)
			var crest:Vector3=stage.breaker_point(x,0.0)
			var z:=crest.z+1.44
			var face_y:=float(series.sample(x,z).x)
			if stage.tube_clearance(x,z)>1.70 and not stage.shell_contact(Vector3(x,face_y+1.50,z),t,.12):
				run_now+=1;run_best=maxi(run_best,run_now)
			else:run_now=0
	check(series.hint_count==0,"Stationary onset bathymetry is re-queried on every physical tick")
	check(active_upload<850,"Tiny starting breaker uploads all the dead stations to GPU")
	check(border_strength<.01,"Simulation window exposes an abrupt unclosed side at the lateral boundary")
	check(first_west>=0.0 and first_east>first_west+.13,"Oblique physical bathymetry fails to peel; both sides switch together")
	check(physical_reentry,"The lip never doubles back: a ramp is not a real barrel")
	check(verified_volume and best_clearance>=2.0,"No rider-sized cavity between face and solid sheet")
	check(run_best>=30,"No continuous usable lane along a moving section")
	check(largest_jump<.24,"Roof spawn or closeout jumps frame-to-frame instead of fading")
	check(radiated>0.0 and hits>5,"Real loss emits no per-tick energy for spray and foam")
	print("moving face: west %.3fs east %.3fs; max room %.3fm; continuous probe %.3fs; mesh Δ %.4fm; dissipation %.1f J / %d samples"
		%[first_west, first_east, best_clearance,run_best*DT,mesh_difference,radiated,hits])
	var deep:=TravellingFace.new()
	deep.additional_depth=4.7
	var negative:Node3D=script.new()
	root.add_child(negative)
	negative.configure(deep.sample,deep.hint,-14.0,14.0,1.0,9.81)
	for k in range(1,240):
		deep.time=k*DT
		negative.advance(DT,deep.time)
		if k%6==0:
			check(negative.breaker_strength(-4.0)<.025,"A deeper bed with the same incoming face still forces an authored barrel")
	deep.additional_depth=0.0;deep.flow_sign=-1.0
	negative.configure(deep.sample,deep.hint,-14.0,14.0,1.0,9.81)
	for k in range(1,180): deep.time=k*DT; negative.advance(DT,deep.time)
	check(negative.breaker_strength(-4.0)<.025,"A receding flow still creates a breaking jet from a timer")
	series.height_scale=0.0
	for k in range(270,360): series.time=k*DT;stage.advance(DT,series.time)
	check(stage.breaker_strength(-3.0)<.025 and stage.tube_clearance(-3.0,-28.0)==0.0,"A vanished swell leaves an invisible solid roof behind")
	# Old callers get a sane gradient and 2D velocity; an assembled field can
	# inject its own material 3D velocity/normal without paying both gradients.
	series.height_scale=1.0
	series.time=1.0
	var probe:=Vector3(-3.0,.11,-30.0)
	var base:Vector4=series.sample(probe.x,probe.z)
	var fallback:Array=stage.fluid_segments(probe,series.time)
	check(fallback.size()==1 and fallback[0].is_bulk and fallback[0].normal.y>.5
		and fallback[0].velocity==Vector3(0,0,base.y),"Bulk fallback loses physical height/normal or flow when no samplers are set")
	var expected_normal:=Vector3(.4,.8,-.25).normalized()
	var expected_velocity:=Vector3(.6,-.3,1.2)
	stage.set_bulk_samplers(func(_x:float,_z:float,_t:float)->Vector3:return expected_velocity,
		func(_x:float,_z:float,_t:float)->Vector3:return expected_normal)
	series.sample_count=0
	var custom:Array=stage.fluid_segments(probe,series.time)
	check(custom.size()==1 and custom[0].normal==expected_normal and custom[0].velocity==expected_velocity,
		"Bulk flow and normal must use the authoritative stage samplers")
	check(series.sample_count==1,"Injected bulk samplers must skip four unnecessary normal gradient reads")
	stage.free();negative.free()
	finish()

func first_mesh_ceiling(stage:Node3D,p:Vector3) -> float:
	var best:=INF
	for child in stage.get_children():
		if not child is MeshInstance3D or child.mesh==null:continue
		var local:Vector3=child.to_local(p)
		for s in child.mesh.get_surface_count():
			var data:Array=child.mesh.surface_get_arrays(s)
			var vertices:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
			var indices:PackedInt32Array=data[Mesh.ARRAY_INDEX]
			for i in range(0,indices.size(),3):
				var point:Variant=Geometry3D.ray_intersects_triangle(local,Vector3.UP,vertices[indices[i]],vertices[indices[i+1]],vertices[indices[i+2]])
				if point!=null:best=minf(best,child.to_global(Vector3(point)).y)
	return best

func first_weld_normal(stage:Node3D,x:float)->Vector3:
	var mesh:Mesh=stage.get_child(0).mesh
	if mesh.get_surface_count()==0:return Vector3.ZERO
	var a:=mesh.surface_get_arrays(0)
	for j in a[Mesh.ARRAY_VERTEX].size():
		if absf(a[Mesh.ARRAY_VERTEX][j].x-x)<.0002 and a[Mesh.ARRAY_COLOR][j].a>.75 and a[Mesh.ARRAY_COLOR][j].b<.001:
			return a[Mesh.ARRAY_NORMAL][j]
	return Vector3.ZERO

func finish() -> void:
	for failure in failures: printerr("FAIL: ",failure)
	print("V2 breaker: %d checks; %s"%[checks,"PASS" if failures.is_empty() else "FAIL"])
	quit(0 if failures.is_empty() else 1)
