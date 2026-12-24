extends SceneTree
# Real touchscreen sequence, not direct commands: choose a shoulder on the first
# paddle stroke, cut back without lifting, then retain control after regripping.
func _initialize(): run.call_deferred()

func run():
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	for frame in 8:
		await process_frame
		if current_scene and current_scene.scene_file_path=="res://prototype/surf_sandbox.tscn":break
	var w=current_scene
	if not w or w.scene_file_path!="res://prototype/surf_sandbox.tscn":
		printerr("Select the analytical sandbox: -- --analytic-sea");quit(1);return
	w.set_physics_process(false);w.sound.set_muted(true)
	var hz:=Engine.physics_ticks_per_second
	var c:=root.get_visible_rect().size*.5
	var side:float=-1. if "left" in OS.get_cmdline_user_args() else 1.
	var pos:=c;var paddle:=false;var cut:float=-1.;var fly:float=-1.;var opposite:float=-1.
	var max_h:=0.;var depth:=0.;var lands:=0;var jumps:=0;var air:=false;var first:=INF
	var change:=0.;var v_before:=0.;var speed_land:=0.;var yaw1:=Vector3.ZERO
	var t0:=InputEventScreenTouch.new()
	t0.index=1;t0.position=c;t0.pressed=true;root.push_input(t0,true)
	for i in range(18*hz):
		var t:=float(i)/hz
		paddle=paddle or w.rider.state==&"swim"
		if cut<0. and t>7. and w.rider.state==&"surf" and w.rider.velocity.x*side>4.:
			cut=t;yaw1=w.rider.heading;v_before=w.rider.velocity.length()
		var sx:=side
		if cut>=0.:sx=side*lerpf(1.,-1.,smoothstep(0.,.16,t-cut))
		var dir:=Vector2(sx*.7,-.65) if paddle else Vector2.UP
		pos=c+dir.normalized()*110.
		if cut>=0. and t-cut>3.0 and w.rider.state==&"surf" and fly<0.:fly=t
		if fly>=0.:
			pos.y-=smoothstep(0.,.1,t-fly)*80.
		if fly<0. or t<=fly+.1 or t>fly+.6:
			if fly>=0. and t>fly+.6 and t<=fly+.6+1./hz:
				var re:=InputEventScreenTouch.new();re.index=1;re.position=c;re.pressed=true;root.push_input(re,true)
			var d:=InputEventScreenDrag.new();d.index=1;d.position=pos;root.push_input(d,true)
		elif t<=fly+.1+1./hz:
			var up:=InputEventScreenTouch.new();up.index=1;up.position=pos;up.pressed=false;root.push_input(up,true)
		w.step_simulation(1./hz)
		if w.rider.state==&"surf":first=minf(first,t)
		if cut>=0. and opposite<0. and w.rider.velocity.x*side < -2.:opposite=t-cut
		if cut>=0. and t-cut>=.2 and t-cut<.2+1./hz:change=rad_to_deg(yaw1.angle_to(w.rider.heading))
		var p:Vector3=w.rider.position
		var gap:float=p.y-w.field.sample_height(p.x,p.z,w.sim_time)
		if w.rider.state==&"air":
			if not air:jumps+=1
			air=true;max_h=maxf(max_h,gap)
		else:
			if air and w.rider.state==&"surf":lands+=1;speed_land=Vector2(w.rider.velocity.x,w.rider.velocity.z).length()
			air=false
			if w.rider.state==&"surf":depth=maxf(depth,-gap)
	print("FLUX ",hz,"Hz side=",side," first=",first," cut=",cut," reversal=",opposite,"s angle@200ms=",change," speed=",v_before," launch=",fly," flights=",jumps," land=",lands," height=",max_h," draft=",depth," landing speed=",speed_land)
	var success:bool= first<7. and opposite>=0. and opposite<1.6 and v_before>3. and change>2. and depth<.12 and not w.rider.last_takeoff.get("manual",false)
	unload_current_scene();await process_frame;await process_frame
	quit(0 if success else 1)
