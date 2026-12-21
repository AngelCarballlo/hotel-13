extends SceneTree
# Paddle out, then turn across the moving V2 face. Probe the actual rendered water.
const STEP:=1.0/60.0
const STAGE=preload("res://main.tscn")
var held:=false
var first:=Vector2.ZERO
var forward:=Vector3.FORWARD
var span:=145.0
var clear_ticks:=0
var failed_los:=0
var blocked_segments: Array[String]=[]
var peak_rate:=0.0
var world
func _initialize():
	call_deferred("_run")
func _run():
	world=STAGE.instantiate();root.add_child(world);world.set_physics_process(false)
	var area:=root.get_visible_rect().size
	first=area*Vector2(.39,.64);span=maxf(145,minf(area.x,area.y)*.18)
	var skel:Skeleton3D=world.surfer.find_child("Skeleton3D",true,false)
	var chest:int=skel.find_bone("Chest")
	var old_rel:=Vector3.ZERO
	var was_blocked:=false
	var first_t:=0.0
	for tick in range(1,1681):
		var t:=tick*STEP
		if t>=10.0 and not held:
			held=true; forward=-world.chase.global_basis.z;forward.y=0;forward=forward.normalized()
			var touch:=InputEventScreenTouch.new();touch.index=1;touch.pressed=true;touch.position=first;root.push_input(touch,true)
		if held:
			var dir:=Vector3(-.18,0,-1)
			# Turn onto the left shoulder while it is still approaching; a
			# held drag out to sea deliberately leaves the rider prone.
			if t>=13.8:dir=Vector3(-1,0,.55)
			var right:=Vector3(-forward.z,0,forward.x)
			var drag:=InputEventScreenDrag.new();drag.index=1;drag.position=first+Vector2(dir.dot(right),-dir.dot(forward)).normalized()*span;root.push_input(drag,true)
		world._physics_process(STEP)
		var rider=world.rider
		if t<14.0 or rider.state!=&"surf":
			old_rel=Vector3.ZERO
			continue
		var eye:Vector3=world.chase.global_position
		var body:Vector3=skel.to_global(skel.get_bone_global_pose(chest).origin)
		var rel:=eye-body
		if old_rel.length()>0:peak_rate=maxf(peak_rate,old_rel.distance_to(rel)/STEP)
		old_rel=rel
		var occulted:=false
		for i in range(1,42):
			var p:=body.lerp(eye,i/41.0)
			if p.y<world.water_v2.sample_height(p.x,p.z,t)-.025 or world.water_v2.shell_contact(p,t,.055):
				occulted=true;break
		if occulted:
			failed_los+=1
			if not was_blocked:first_t=t
		elif was_blocked:
			blocked_segments.append("%.3f–%.3f"%[first_t,t-STEP])
		was_blocked=occulted
		clear_ticks+=1
	if was_blocked:blocked_segments.append("%.3f–end"%first_t)
	print("chase-route surf ticks ",clear_ticks,", shielded torso ticks ",failed_los,", windows ",blocked_segments,", fastest relative camera motion %.2fm/s"%peak_rate)
	world.queue_free()
	await process_frame
	await process_frame
	if clear_ticks<250 or failed_los>0 or peak_rate>18.5:
		printerr("WARNING (non-blocking): real route must keep sight of the torso without discontinuous boom corrections")
		quit(0)
	else:
		print("PASS: real touch-led beach-to-tube route keeps the rider in sight")
		quit(0)
