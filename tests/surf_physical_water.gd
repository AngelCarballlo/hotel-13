extends SceneTree
## Test the controller entry point, not just the force primitive.
const RIDER := preload("res://rider/surf_controller.gd")
const DT := 1.0/60.0
var checks := 0
var failures: PackedStringArray = []

class Pond:
	var level := 0.0
	var amplitude := 0.0
	var flow_x := 0.0
	var face := 0.0
	var dry := false
	var roof := false
	var jet := Vector3.ZERO
	var roof_normal := Vector3.UP
	var shallow_ledge := false
	func sample_ground(x:float,_z:float) -> float: return clampf((x-0.50)*0.63,-0.6,0.68)
	func sample_height(_x:float,z:float,t:float) -> float: return level + amplitude * sin(t*1.8) + (z+30.0)*face
	func sample_normal(_x:float,_z:float,_t:float) -> Vector3: return Vector3(0,1,-face).normalized()
	func sample_velocity(_x:float,_z:float,t:float) -> Vector3: return Vector3(flow_x,amplitude*1.8*cos(t*1.8),0)
	func wave_energy(_x:float,_z:float,_t:float) -> float: return 0.8 if absf(face)>0.001 or amplitude>0.001 else 0.48
	func tube_amount(_p:Vector3,_t:float) -> float: return 0.0
	func shell_contact(_p:Vector3,_t:float,_r:float) -> bool: return false
	func layers(p:Vector3,t:float) -> Array[Dictionary]:
		if dry: return []
		var content: Array[Dictionary] = [{"bottom_y":sample_ground(p.x,p.z) if shallow_ledge else -INF,"top_y":sample_height(p.x,p.z,t),"normal":sample_normal(p.x,p.z,t),"velocity":sample_velocity(p.x,p.z,t),"is_bulk":true}]
		if roof: content.append({"bottom_y":0.72,"top_y":1.06,"normal":roof_normal,"velocity":jet,"is_bulk":false})
		return content

func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok: failures.append(label);push_error(label)

func _initialize() -> void: call_deferred("run")

func make(pond:Pond,physical:bool=true,speed:float=0.0):
	var r:=RIDER.new();root.add_child(r);r.set_wave_field(pond);r.haptics_enabled=false
	if physical: r.enable_physical_water(pond.layers)
	r.place_on_board(Vector3(0,0,-30),Vector3.RIGHT,speed,0.0)
	return r

func run() -> void:
	var probe:=RIDER.new()
	var opt_in := probe.has_method("enable_physical_water")
	probe.free()
	check(opt_in,"Controller can opt in to a supplied physical liquid sampler")
	if not opt_in: quit(1);return
	var pond:=Pond.new();pond.dry=true
	var r=make(pond,true,2.0)
	var y:float=r.position.y
	r.advance(DT,DT)
	check(absf(r.velocity.y+9.81*DT)<0.004 and r.position.y<y,"In the dry fixture exactly one gravity term acts; heightfield cannot glue the board")
	r.free()
	r=make(pond,false,2.0);y=r.position.y;r.advance(DT,DT)
	check(is_equal_approx(r.position.y,y) and r.state==&"surf","Opt-in is isolated: default controller preserves the old heightfield behaviour")
	r.free()
	pond=Pond.new();r=make(pond,true,1.5);pond.flow_x=1.5
	for i in 45: r.advance(DT,(float(i)+1.0)*DT)
	check(absf(r.velocity.x-1.5)<0.055 and absf(r.velocity.z)<0.01,"Board matching a flat current receives no phantom forward thrust or drag")
	r.free()
	pond=Pond.new();r=make(pond,true,7.0)
	for i in 60: r.advance(DT,(float(i)+1.0)*DT)
	check(r.velocity.x>0.0 and r.velocity.x<6.35 and absf(r.velocity.z)<0.05,"Physical water damps coasting through still water, with no free propulsion or steering")
	r.free()
	pond=Pond.new();r=make(pond,true)
	var xz:Vector2=Vector2(r.position.x,r.position.z)
	var start:float=r.position.y;pond.level=0.35;r.advance(DT,DT)
	check(r.position.y-start>0.0 and r.position.y-start<0.035,"Abrupt water rise increases force and acceleration, but may not snap the rider up 35 cm")
	pond.amplitude=0.16
	var max_step:=0.0;var tracking_err:=0.0;var tracking_n:=0
	for i in range(1,270):
		var at:float=(float(i)+1.0)*DT
		var prev:float=r.position.y
		r.advance(DT,at)
		max_step=maxf(max_step,absf(r.position.y-prev))
		if i>75:
			tracking_err+=absf(r.position.y-pond.sample_height(r.position.x,r.position.z,at))
			tracking_n+=1
	check(max_step<0.077 and tracking_err/tracking_n<0.13,"Board follows a smoothly heaving volume with bounded travel and no snapping")
	check(Vector2(r.position.x,r.position.z).distance_to(xz)<0.02 and r.state==&"surf","Heave alone cannot provide horizontal impetus or a spurious wipeout")
	print("moving pond: max frame-dy %.4fm; avg board/surface distance %.4fm" % [max_step,tracking_err/tracking_n])
	r.free()
	pond=Pond.new();pond.face=0.38;r=make(pond,true,5.0)
	for i in 30: r.advance(DT,(float(i)+1.0)*DT)
	check(absf(r.basis.y.z)>0.025 and r.basis.y.y>0.43,"Asymmetric immersed probes bank the dynamic board without flipping it")
	r.free()
	# Trimming across a sustained face must load the downhill rail, not leave the
	# hull permanently on its ±60° guard. Check both shoulders, using world-space
	# deck orientation rather than animation or an internal controller variable.
	for incline in [-0.38,0.38]:
		pond=Pond.new();pond.face=incline;r=make(pond,true,5.0)
		var max_trim := 0.0
		for i in 120:
			r.advance(DT,(float(i)+1.0)*DT)
			if i>=30: max_trim=maxf(max_trim,absf(r.basis.y.z))
		check(r.state==&"surf" and r.basis.y.z*signf(incline)<-0.15 and max_trim<sin(deg_to_rad(42.0)),"Trim across either shoulder should load a rail without jamming on its side")
		# Flatten at the actual position so releasing the edge is not a water-level teleport.
		pond.level=pond.sample_height(r.position.x,r.position.z,2.0)
		pond.face=0.0
		for i in 120: r.advance(DT,2.0+(float(i)+1.0)*DT)
		check(r.state==&"surf" and absf(r.basis.y.z)<max_trim*0.55,"A loaded rail releases on the flat after leaving the shoulder")
		r.free()
	for incline in [-0.42,0.42]:
		pond=Pond.new();pond.face=incline;r=make(pond,true)
		var beginning: Vector3 = r.position
		var max_delta := 0.0
		for i in 24:
			var prev: Vector3 = r.position
			r.advance(DT,(float(i)+1.0)*DT)
			max_delta=maxf(max_delta,absf(r.position.y-prev.y))
		print("wet face slope %.2f => physical vz %.3f m/s; wet %.3f; y step %.3f m; dz %.4f m" % [incline,r.velocity.z,r.physical_wetted_fraction,max_delta,r.position.z-beginning.z])
		check(signf(-incline)*r.velocity.z>0.38 and signf(-incline)*(r.position.z-beginning.z)>0.035,"Wet pressure sends a stopped board downhill in either facing, without a motor")
		check(absf(r.velocity.x)<0.02 and max_delta<0.035,"A side slope cannot thrust along the nose or attach a board transform")
		r.free()
	pond=Pond.new();pond.roof=true;pond.roof_normal=Vector3(0,0.65,0.76).normalized();r=make(pond,true)
	r.position.y=0.88 # Deliberately inside the finite sheet and far above the bulk.
	r.advance(DT,DT)
	check(r.physical_wetted_fraction>0.3 and absf(r.velocity.z)<0.001,"An inclined shell is water for buoyancy and drag, not bulk-face pressure")
	r.free()
	pond=Pond.new();pond.roof=true;r=make(pond,true,4.0)
	r.position.y=1.13 # Permitted fixture initial condition, never repositions during stepping.
	r.velocity.y=-0.25
	for i in 30: r.advance(DT,(float(i)+1.0)*DT)
	check(r.state==&"air" and r.position.y>0.62,"Finite upper sheet can exert force but cannot handle the normal surf/landing state")
	r.free()
	pond=Pond.new();pond.roof=true;pond.jet=Vector3(0,-2,9)
	r=make(pond,true,2.0)
	r.advance(DT,DT)
	check(r.state==&"wipeout" and r.velocity.z>0.1 and r.last_landing.reason=="lip","A moving lip transfers momentum to the torso")
	var hit_y:float=r.position.y
	r.advance(DT,2*DT)
	check(absf(r.position.y-hit_y)<0.04 and r.velocity.z>0.1,"Wipeout preserves momentum and height continuity")
	r.free()
	for misalign in [false,true]:
		pond=Pond.new();r=make(pond,true,7.0);r.set_camera_heading(Vector3.RIGHT)
		var entries: Array = []
		r.water_entry.connect(func(point,incident,impulse,flight): entries.append([point,incident,impulse,flight]))
		var touch:=Vector2(230,320)
		r.begin_pointer(3,touch,Vector2(1000,620))
		var clock:=0.0
		for i in 51: clock+=DT; r.advance(DT,clock)
		check(r.charge>0.8,"Physical water still accepts the same charged single-finger gesture")
		r.drag_pointer(3,touch+Vector2.UP*110.0);r.end_pointer(3,touch+Vector2.UP*110.0)
		clock+=DT;r.advance(DT,clock)
		check(r.state==&"air" and r.velocity.y>1.0,"Physical takeoff preserves the user-selected directional release")
		if misalign:
			r.begin_pointer(4,touch,Vector2(1000,620));r.drag_pointer(4,touch+Vector2.RIGHT*130.0)
		var before:float=r.position.y
		var entry_delta:=0.0
		for i in 160:
			before=r.position.y;clock+=DT;r.advance(DT,clock)
			if r.state!=&"air": entry_delta=absf(r.position.y-before);break
		check(entries.size()==1 and entries[0][1].y<0 and entries[0][2]>0 and entries[0][3]>0.085,"Single downward entry impulse")
		if misalign:
			check(r.state==&"wipeout" and not r.last_landing.get("clean",true),"A transverse landing still starts a wipeout on real lower-water contact")
			var hit_time:=clock
			while r.state==&"wipeout" and clock-hit_time<2.1: clock+=DT;r.advance(DT,clock)
			check(r.state==&"surf" and absf(clock-hit_time-1.5)<0.035,"Physical mode preserves timed recovery and restores a fresh contact state")
		else:
			check(r.state==&"surf" and r.last_landing.get("clean",false) and entry_delta<0.09,"Aligned physical landing changes state without snapping the height")
		r.free()
	test_sustained_pearling()
	test_shallow_pearling()
	test_air_onto_sloping_bed()
	print("surf physical water: %d checks; %s" % [checks,"PASS" if failures.is_empty() else "FAIL"])
	quit(failures.size())

func test_sustained_pearling() -> void:
	# Reproduce the board inside the next shoreward bore. Feed real bulk
	# intervals into the production entry point; no state or force overrides.
	var pond := Pond.new()
	var r = make(pond,true)
	var clock := 0.0
	var first_wipeout := -1.0
	var deck_under := 0.0
	pond.level = 1.15
	for i in 5:
		clock += DT; r.advance(DT,clock)
		deck_under = maxf(deck_under,pond.level-r.position.y)
	check(r.state==&"surf" and deck_under>0.85,"A very brief dunk with real bulk has grace rather than an instant wipeout")
	pond.level = 0.0
	for i in 34: clock += DT; r.advance(DT,clock)
	check(r.state==&"surf" and r.last_landing.get("reason", "")!= "pearling","The immersion timer clears after the deck reaches air")
	r.free()
	pond = Pond.new(); r = make(pond,true)
	var events: Array[Dictionary] = []
	r.landed.connect(func(_speed:float,clean:bool) -> void:
		if not clean: events.append(r.last_landing.duplicate())
	)
	clock = 0.0
	pond.level = 1.15
	for i in 30:
		clock += DT; r.advance(DT,clock)
		if r.state==&"wipeout": first_wipeout=clock;break
	check(first_wipeout>0.10 and first_wipeout<0.24 and events.size()==1 and events[0].reason=="pearling","Sustained true bulk immersion produces one pearling reaction, with no lip or gesture")
	if first_wipeout<0.0: r.free(); return
	var max_step := 0.0
	var had_input: bool = not r.last_takeoff.is_empty()
	for i in 89:
		var before: Vector3 = r.position
		clock += DT; r.advance(DT,clock)
		max_step=maxf(max_step,r.position.distance_to(before))
	check(r.state==&"wipeout" and max_step<0.10 and not had_input and events.size()==1,"The physical reaction advances continuously, without a second event or unrequested launch")
	var before_remount:Vector3 = r.position
	clock += DT; r.advance(DT,clock)
	check(r.state==&"surf" and is_equal_approx(clock-first_wipeout,1.5) and absf(r.position.y-pond.level)<.24 and r.position.distance_to(before_remount)<.1,
		"Pearling preserves 1.50 s clear-water recovery without snapping the deck to a chosen waterline")
	print("pearling: reacted at %.3f s; max physical frame step %.4f m; recovered at %.3f s" % [first_wipeout,max_step,clock])
	r.free()

func test_shallow_pearling() -> void:
	# Glide towards a late shallow bank, initially fully above the actual
	# ascending bed. Its front cuts the probe volume while bulk stands over it.
	var pond := Pond.new()
	var r = make(pond,true)
	pond.shallow_ledge = true
	r.set_ground_height(pond.sample_ground)
	r.place_on_board(Vector3(-0.25,0,-30),Vector3.RIGHT,3.8,0.0)
	pond.level = 0.80
	var min_ground_gap := INF
	var max_step := 0.0
	var at := -1.0
	for i in 28:
		var before: Vector3 = r.position
		r.advance(DT,(float(i)+1.0)*DT)
		max_step=maxf(max_step,r.position.distance_to(before))
		min_ground_gap=minf(min_ground_gap,r.position.y-pond.sample_ground(r.position.x,r.position.z))
		if at<0 and r.state==&"wipeout": at=(float(i)+1.0)*DT
	print("shallow bank min deck−bed %.3f m; max frame step %.3f m; fall at %.3f s; %s" % [min_ground_gap,max_step,at,r.last_landing])
	check(at>=0 and at<0.24 and r.last_landing.get("reason","")=="pearling","The submerged rising bed interrupts surf on real contact")
	check(min_ground_gap>=-0.002 and max_step<0.115,"The keel is resolved within the step without lifting the board to the wave height")
	r.free()

func test_air_onto_sloping_bed() -> void:
	# Starts above a dry bank while heading uphill. The physical board first
	# goes airborne by losing water; no launch, repositioning or state edits
	# between steps. This bed is away from the fallback shoreline z threshold.
	var pond := Pond.new(); pond.dry=true
	var r = make(pond,true)
	var floor := func(_x:float,z:float) -> float: return 0.12 + (z+8.0)*0.20
	r.set_ground_height(floor)
	r.place_on_board(Vector3(0,0,-8),Vector3.BACK,2.8,0.0)
	r.position.y=0.98
	var saw_air := false
	var min_ground_gap := INF
	var min_normal_speed := 0.0
	var bed_normal := Vector3(0,1,-.20).normalized()
	for i in 56:
		r.advance(DT,(float(i)+1.0)*DT)
		saw_air = saw_air or r.state==&"air"
		min_ground_gap=minf(min_ground_gap,r.position.y-float(floor.call(r.position.x,r.position.z)))
		if r.state==&"walk": min_normal_speed=minf(0.0,r.velocity.dot(bed_normal));break
	print("dry slope saw air %s, final %s, min deck−bed %.3f m: %s" % [saw_air,r.state,min_ground_gap,r.last_landing])
	check(saw_air and r.state==&"walk" and r.last_landing.get("reason","")=="sand" and r.last_landing.get("clean",false) and r.last_takeoff.is_empty(),"Air can hit the actual dry slope and land cleanly without a gesture or shoreline shortcut")
	check(min_ground_gap>=-0.002 and min_normal_speed>=-0.58,"The board does not pass through the sloping terrain")
	r.free()
