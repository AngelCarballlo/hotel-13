extends SceneTree
## No fixture spawn inside a wave. Starts at the actual beach entry; an uncut,
## fixed-clock sequence of InputEventScreenTouch/Drag drives every metre.
## godot --headless --path . -s res://tests/surf_beach_route.gd
const FIELD := preload("res://ocean/wave_field.gd")
const RIDER := preload("res://rider/surf_controller.gd")
const DT := 1.0/60
const P := Vector2(260,240)

func _initialize() -> void: call_deferred("run")

func push_touch(down:bool, point:Vector2) -> void:
	var touch:=InputEventScreenTouch.new(); touch.index=1; touch.pressed=down; touch.position=point
	root.push_input(touch,true)

func push_drag(point:Vector2) -> void:
	var drag:=InputEventScreenDrag.new(); drag.index=1; drag.position=point; root.push_input(drag,true)

func run() -> void:
	FIELD.configure(0.55,0)
	var rider:=RIDER.new(); rider.position=Vector3(0,0.42,6); rider.set_wave_field(FIELD); root.add_child(rider)
	rider.set_ground_height(func(_x:float,z:float)->float: return z*(0.29 if z<0.0 else 0.07))
	rider.set_camera_heading(Vector3.FORWARD); rider.haptics_enabled=false
	var t:=0.0; var held:=false; var last:=P; var exit_requested:=false; var fell:=false
	var vp:=root.get_visible_rect().size
	var span:=maxf(145.0,minf(vp.x,vp.y)*0.18)
	var adjustments:=0; var clear_frames:=0; var in_frames:=0; var best:=0; var entry:=-1.0; var distance:=0.0
	var run_distance:=0.0; var min_roof:=INF; var last_p:=rider.position
	var states:=PackedStringArray(["walk"])
	for frame in 1850:
		t+=DT
		# Watch the first set from shore for ten seconds. World space is never
		# changed by this driver; phase 2 is a directed thumb drag, not a path.
		if t>=10.0 and not held: push_touch(true,P); held=true
		if held:
			var direction:=Vector2(-0.18,-1.0)
			# Just three thumb adjustments after setting out: a diagonal turn,
			# a near-sideways trim along the wall, then down and out. No sample,
			# lane coordinate, hidden steering, or frame-by-frame aim is used.
			if t>19.0: direction=Vector2(1.0, -0.90 if t<19.82 else -0.20)
			if t>=23.85: direction=Vector2(1.0,1.90); exit_requested=true
			var next:=P+direction.normalized()*span
			if next.distance_to(last)>0.01: last=next; push_drag(last); adjustments+=1
		rider.advance(DT,t)
		if states[-1]!=String(rider.state): states.append(String(rider.state))
		if rider.state==&"wipeout": fell=true; break
		var coverage:=FIELD.tube_amount(rider.position+Vector3.UP*0.65,t)
		if rider.state==&"surf" and coverage>0.45:
			if in_frames==0: entry=t
			in_frames+=1; best=maxi(best,in_frames)
			run_distance+=Vector2(rider.position.x-last_p.x,rider.position.z-last_p.z).length()
			distance=maxf(distance,run_distance); min_roof=minf(min_roof,FIELD.tube_clearance(rider.position.x,rider.position.z,t))
		else: in_frames=0; run_distance=0.0
		last_p=rider.position
		if exit_requested and rider.state==&"surf" and coverage<0.05: clear_frames+=1
		else: clear_frames=0
		if clear_frames>=30: break
	if held: push_touch(false,last)
	var pass_route:=not fell and states==PackedStringArray(["walk","swim","surf"]) and clear_frames>=30 and best*DT>=4.0 and distance>23.0 and adjustments==4
	print("beach→tube, one touch/four directions: states=%s, shell entry %.3fs, %.3fs continuously under shell/%.2fm, minimum roof clearance %.2fm, open shoulder confirmed %.3fs, wipeout=%s" % [states,entry,best*DT,distance,min_roof,t,fell])
	rider.free()
	if not pass_route: push_error("Normal beach-to-tube route failed; no teleports or forced state are permitted")
	else: print("PASS uncut beach→swim→caught break→tube→open shoulder")
	quit(0 if pass_route else 1)
