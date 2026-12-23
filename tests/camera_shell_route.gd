extends SceneTree
# Paddle out, then turn across the moving V2 face. Probe the actual rendered water.
var step := 1.0/60.0
const STAGE=preload("res://main.tscn")
var held:=false
var first:=Vector2.ZERO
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
	# The headless camera replay does not pump the audio mixer during the route.
	world.sound.set_muted(true)
	step = 1.0/Engine.physics_ticks_per_second
	var area:=root.get_visible_rect().size
	first=area*.5;span=minf(180,first.y*.9)
	var skel:Skeleton3D=world.surfer.find_child("Skeleton3D",true,false)
	var chest:int=skel.find_bone("Chest")
	var old_rel:=Vector3.ZERO
	var was_blocked:=false
	var first_t:=0.0
	for tick in range(1,roundi(15.0/step)+1):
		var t:=tick*step
		if not held:
			held=true
			var touch:=InputEventScreenTouch.new();touch.index=1;touch.pressed=true;touch.position=first;root.push_input(touch,true)
		if held:
			var dir:=Vector3(-.18,0,-1)
			# Timed screen-space swipes, not rider placement or camera steering.
			var turn := 8.42 if Engine.physics_ticks_per_second==30 else 7.82
			if t>=turn:dir=Vector3(1,0,.1)
			if t>12.4:dir=Vector3(1,0,-.28)
			if t>13.25:dir=Vector3(1,0,.55)
			var drag:=InputEventScreenDrag.new();drag.index=1;drag.position=first+Vector2(dir.x,dir.z).normalized()*span;root.push_input(drag,true)
		if not world.step_simulation(step): quit(1);return
		var rider=world.rider
		if rider.state!=&"surf":
			old_rel=Vector3.ZERO
			continue
		var eye:Vector3=world.chase.global_position
		var body:Vector3=skel.to_global(skel.get_bone_global_pose(chest).origin)
		var rel:=eye-body
		if old_rel.length()>0:peak_rate=maxf(peak_rate,old_rel.distance_to(rel)/step)
		old_rel=rel
		var occulted:=false
		for i in range(1,42):
			var p:=body.lerp(eye,i/41.0)
			if p.y<world.water_v2.sample_height(p.x,p.z,world.sim_time)-.025 or world.water_v2.shell_contact(p,world.sim_time,.055):
				occulted=true;break
		if occulted:
			failed_los+=1
			if not was_blocked:first_t=t
		elif was_blocked:
			blocked_segments.append("%.3f–%.3f"%[first_t,t-step])
		was_blocked=occulted
		clear_ticks+=1
	if was_blocked:blocked_segments.append("%.3f–end"%first_t)
	print("chase-route surf ticks ",clear_ticks,", shielded torso ticks ",failed_los,", windows ",blocked_segments,", fastest relative camera motion %.2fm/s"%peak_rate)
	world.queue_free()
	await process_frame
	await process_frame
	if clear_ticks*step<250.0/60.0 or failed_los>0 or peak_rate>18.5:
		printerr("FAIL: real route must keep sight of the torso without discontinuous boom corrections")
		quit(1)
	else:
		print("PASS: real touch-led beach-to-tube route keeps the rider in sight")
		quit(0)
