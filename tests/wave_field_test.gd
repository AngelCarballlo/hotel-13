extends SceneTree
## Run with godot --headless --path . --script res://tests/wave_field_test.gd

var failures: PackedStringArray = []
var checks := 0

func expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok and failures.size() < 15:
		failures.append(why)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var url := "res://ocean/wave_field.gd"
	expect(ResourceLoader.exists(url), "Missing physical water field: the board has no surface or navigable tube")
	if not failures.is_empty():
		finish()
		return
	var w: Script = load(url)
	w.configure(0.55,0)
	var t := 0.0
	var x: float = w.pocket_x_near(0.0,t)
	var z: float = w.crest_z(x,t)
	var h: float = w.sample_height(x,z,t)
	expect(h-w.sample_height(x,z+7.0,t)>3.0,"Reef wave needs a surfable face, not a cosmetic ripple")
	var broke_x := x-40.0
	var broke_z: float = w.crest_z(broke_x,t)
	var outer_x := x+50.0
	var outer_z: float = w.crest_z(outer_x,t)
	var main_height: float = h-w.sample_height(x,z+6.5,t)
	expect((w.sample_height(broke_x,broke_z,t)-w.sample_height(broke_x,broke_z+6.5,t))/main_height<.66,"Spent whitewater holds an unbroken wall instead of dissipating shoreward")
	expect((w.sample_height(outer_x,outer_z,t)-w.sample_height(outer_x,outer_z+6.5,t))/main_height<.79,"Offshore shoulder has full reef height before the swell shoals")
	expect(w.crest_z(x,t+0.25)>z+0.27,"Crest must propagate shoreward")
	expect(w.pocket_x_near(x,t+0.8)>x+3.0,"Breaking edge must peel along the coast")
	expect(absf(w.sample_height(x,-1,t))<0.24,"Do not drive a full oceanic swell through the beach")
	for probe in [Vector3(-3.2,t,-30.4),Vector3(32,1.3,-86.2),Vector3(130,20,-42.5),Vector3(-16.1,14.7,-8.4)]:
		validate_local_field(w,probe.x,probe.z,probe.y)
	var lowest := INF
	for time_index in range(19):
		t = time_index*0.9
		var cx: float = w.pocket_x_near(6.5*t,t)
		for k in range(-6,8):
			x = cx+k
			var lane: Vector3 = w.tube_lane(x,t)
			var roof := roof_from_mesh(w,x,lane.z,t)
			var space: float = w.tube_clearance(x,lane.z,t)
			expect(roof != INF,"No physical roof found over geometric riding line")
			if roof == INF:
				continue
			lowest=minf(lowest,roof-lane.y)
			expect(roof-lane.y>2.05,"Tube too low for a real surfer: %.3fm" % (roof-lane.y))
			expect(absf(roof-lane.y-space)<0.047,"Physical roof query and drawn section disagree")
			expect(w.tube_amount(lane+Vector3.UP*.65,t)>0.42,"Inside tube cannot be distinguished from outside")
			expect(not w.shell_contact(lane+Vector3.UP*1.6,t,0.12),"Rider's head hits ceiling on intended line")
			expect(w.shell_contact(Vector3(x,roof,lane.z),t,0.12),"Overhang does not collide at its drawn position")
			var root: Vector3 = w.breaker_point(x,0.0,t)
			expect(absf(root.y-w.sample_height(x,root.z,t))<0.015,"Curl seam detached from visual/physical floor")
			var tip: Vector3 = w.breaker_point(x,PI,t)
			var nose_z := -INF
			for a in range(21):
				nose_z=maxf(nose_z,w.breaker_point(x,PI*float(a)/20.0,t).z)
			expect(nose_z>tip.z+0.10,"Lip is not re-entrant; this is only an extruded awning")
			expect(w.tube_clearance(x,lane.z+7.0,t)==0.0,"Shoreward exit is falsely occluded")
	var p: float = w.pocket_x_near(0.0,0.0)
	var mid:Vector3=w.breaker_point(p,PI*.49,0.0)
	var tangent_x:Vector3=w.breaker_point(p+.08,PI*.49,0.0)-w.breaker_point(p-.08,PI*.49,0.0)
	var tangent_arc:Vector3=w.breaker_point(p,PI*.50,0.0)-w.breaker_point(p,PI*.48,0.0)
	var outer:=tangent_arc.cross(tangent_x).normalized()
	expect(w.shell_contact(mid+outer*.15,0.0,.025),"Solid water shell ignored a head entering its outer 15 cm")
	expect(not w.shell_contact(mid-outer*.17,0.0,.025),"Solid volume grew into the free inner riding lane")
	var ahead:Vector3=w.breaker_point(p+19.0,PI,0.0)
	var shoulder_root:Vector3=w.breaker_point(p+19.0,0.0,0.0)
	expect(ahead.y>shoulder_root.y-0.42,"Leading shoulder still has a closed hanging curtain instead of unrolling toward open sky")
	var front: Vector3 = w.tube_lane(p+34.0,0.0)
	expect(w.tube_amount(front+.65*Vector3.UP,0.0)<0.08,"Open shoulder still classified as a barrel")
	var old: Vector3 = w.tube_lane(p-25.0,0.0)
	expect(w.tube_clearance(old.x,old.z,0.0)<1.50,"Broken tail is not collapsing to white water")
	w.configure(0.02,0)
	var calm: float = w.sample_height(p,w.crest_z(p,0.0),0.0)
	var slow: float = w.crest_z(p,1.0)-w.crest_z(p,0.0)
	w.configure(0.98,0)
	var wild: float = w.sample_height(p,w.crest_z(p,0.0),0.0)
	var fast: float = w.crest_z(p,1.0)-w.crest_z(p,0.0)
	expect(fast>slow+0.25,"Storm and calm waves still travel at identical speed")
	expect(wild>calm+2.2,"Sea conditions must alter physical height, not just colour")
	w.configure(0.55,83)
	var seeded: float = w.sample_height(5.1,-34,3.8)
	w.configure(0.55,0)
	expect(absf(w.sample_height(5.1,-34,3.8)-seeded)>0.015,"Session seed does not vary swell")
	w.configure(0.55,83)
	expect(absf(w.sample_height(5.1,-34,3.8)-seeded)<0.00001,"Restore same session must reproduce the water")
	w.configure(0.55,0)
	expect(w.has_method("prepare_column") and w.has_method("height_in_column"),"Water renderer has no shared batched sampling path")
	if w.has_method("height_in_column"):
		for probe in [Vector2(-56.8,14),Vector2(.6,0.32),Vector2(185,180.13)]:
			var col: Vector4 = w.prepare_column(probe.x,probe.y)
			for depth in [-89,-56,-35,-33,-29,-17,-9,-3,2]:
				expect(absf(w.height_in_column(col,depth)-w.sample_height(probe.x,depth,probe.y))<0.00005,"Batch renderer diverged from board physics")
	print("minimum geometric clearance sampled: %.3f m" % lowest)
	finish()

func roof_from_mesh(w: Script, x: float, z: float, t: float) -> float:
	# Ray vs the section segments, independent of the closed-form physical intersection.
	var result := INF
	var prev: Vector3 = w.breaker_point(x,0.0,t)
	for i in range(1,35):
		var curr: Vector3 = w.breaker_point(x,PI*float(i)/34.0,t)
		if (prev.z-z)*(curr.z-z)<=0.0 and absf(curr.z-prev.z)>0.00001:
			result=minf(result,lerpf(prev.y,curr.y,(z-prev.z)/(curr.z-prev.z)))
		prev=curr
	return result

func validate_local_field(w: Script, x: float, z: float, t: float) -> void:
	var d := 0.02
	var hx: float=(w.sample_height(x+d,z,t)-w.sample_height(x-d,z,t))/(2.0*d)
	var hz: float=(w.sample_height(x,z+d,t)-w.sample_height(x,z-d,t))/(2.0*d)
	var ht: float=(w.sample_height(x,z,t+d)-w.sample_height(x,z,t-d))/(2.0*d)
	var norm: Vector3 = w.sample_normal(x,z,t)
	var flow: Vector3 = w.sample_velocity(x,z,t)
	expect(norm.is_finite() and norm.y>0.0 and absf(norm.length()-1.0)<0.001 and norm.dot(Vector3(-hx,1,-hz).normalized())>.998,"Rider normal does not follow rendered slope")
	expect(flow.is_finite() and absf(flow.y-(ht+flow.x*hx+flow.z*hz))<.08,"Water velocity violates moving surface contact condition")

func finish() -> void:
	for err in failures:
		printerr("FAIL: ",err)
	print("wave field: ",checks," checks; ","PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)
