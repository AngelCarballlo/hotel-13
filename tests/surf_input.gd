extends SceneTree
## Route Godot input events through the viewport, including an actual GUI control.
const FIELD := preload("res://ocean/wave_field.gd")
const RIDER := preload("res://rider/surf_controller.gd")
const DT := 1.0/60
const P := Vector2(260, 260)
var faults: PackedStringArray=[]

func check(ok:bool, label:String) -> void:
	if not ok: faults.append(label); push_error(label)

func contact(is_touch:bool, is_down:bool, p:Vector2, id:=1, cancelled:=false) -> InputEvent:
	if is_touch:
		var touch:=InputEventScreenTouch.new(); touch.index=id; touch.position=p; touch.pressed=is_down; touch.canceled=cancelled; return touch
	var click:=InputEventMouseButton.new(); click.button_index=MOUSE_BUTTON_LEFT; click.pressed=is_down; click.position=p; click.global_position=p; click.canceled=cancelled; return click

func drag(is_touch:bool, p:Vector2, id:=1) -> InputEvent:
	if is_touch:
		var motion:=InputEventScreenDrag.new(); motion.index=id; motion.position=p; return motion
	var motion:=InputEventMouseMotion.new(); motion.position=p; motion.global_position=p; motion.button_mask=MOUSE_BUTTON_MASK_LEFT; return motion

func tick(r, clock:float, ticks:int) -> float:
	for i in ticks: clock+=DT; r.advance(DT,clock)
	return clock

func _initialize() -> void: call_deferred("run")

func run() -> void:
	FIELD.configure(0.55,0)
	var r:=RIDER.new(); root.add_child(r); r.set_wave_field(FIELD); r.haptics_enabled=false
	var records:=[]
	for is_touch in [false,true]:
		r.place_on_board(Vector3(0,0,-80),Vector3.RIGHT,7,0); r.set_camera_heading(Vector3.RIGHT)
		root.push_input(contact(is_touch,true,P),true)
		var clock:=tick(r,0,45)
		check(r.charge>0.5,"Viewport routes a stationary hold to the rider for %s" % ("touch" if is_touch else "mouse"))
		if is_touch:
			root.push_input(contact(true,true,P+Vector2.RIGHT*20,5),true)
			root.push_input(contact(true,false,P+Vector2.RIGHT*100,5),true)
			check(r.charge>0.5,"A second finger cannot hijack a charged jump")
		root.push_input(drag(is_touch,P+Vector2.UP*100),true)
		root.push_input(contact(is_touch,false,P+Vector2.UP*100),true)
		clock=tick(r,clock,1)
		check(r.state==&"air","Viewport press→hold→drag→release causes takeoff for both devices")
		records.append(r.velocity)
	check(records[0].distance_to(records[1])<0.015,"Mouse and touch feed identical gesture/board physics")
	# A chase camera can end up looking back along the original line.
	# Holding must not feed back, but a gradual new arc must follow the view.
	for is_touch in [false, true]:
		r.place_on_board(Vector3(0,0,-80),Vector3.FORWARD,7,0)
		r.set_camera_heading(Vector3.FORWARD)
		root.push_input(contact(is_touch,true,P),true)
		root.push_input(drag(is_touch,P+Vector2.UP*96),true)
		r.set_camera_heading(Vector3.BACK)
		root.push_input(drag(is_touch,P+Vector2(1,-96)),true)
		check(r._to_world(r._gesture.steering).z < -.99, "Camera rotation and one-pixel jitter preserve the held line")
		for i in range(1,31):
			var arc := Vector2.UP.rotated(PI*i/60.0)
			root.push_input(drag(is_touch,P+arc*96),true)
		check(r._to_world(r._gesture.steering).x < -.99, "A gradual right turn follows screen right after a 180 degree camera turn")
		var center: Vector2 = r._gesture.origin
		root.push_input(drag(is_touch,center),true)
		var time := tick(r,0,45)
		check(r.jump_armed, "A carve can flow directly into a crouch")
		root.push_input(drag(is_touch,center+Vector2.UP*60),true)
		root.push_input(contact(is_touch,false,center+Vector2.UP*60),true)
		tick(r,time,1)
		check(r.state == &"air", "One continuous gesture can steer, crouch and launch")
	# Mobile platforms sometimes flag a cancellation without reporting pressed=false.
	r.place_on_board(Vector3(0,0,-80),Vector3.RIGHT,7,0)
	root.push_input(contact(true,true,P),true); var t:=tick(r,0,43)
	root.push_input(contact(true,true,P,1,true),true)
	root.push_input(contact(true,false,P+Vector2.UP*100),true); t=tick(r,t,2)
	check(r.state==&"surf" and r.charge==0.0,"System cancellation with a stale pressed bit must not launch on a later release")
	root.push_input(contact(false,true,P),true); t=tick(r,t,42)
	r.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	root.push_input(contact(false,false,P+Vector2.UP*100),true); t=tick(r,t,2)
	check(r.charge==0.0 and r.state==&"surf","Application focus loss discards pointer ownership and buffered jumps")
	root.push_input(contact(true,true,P),true); t=tick(r,t,42)
	r.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	root.push_input(contact(true,false,P+Vector2.UP*100),true); t=tick(r,t,2)
	check(r.charge==0.0 and r.state==&"surf","Backgrounding a mobile app clears the held touch even before a window focus event")
	root.push_input(contact(true,true,P),true); t=tick(r,t,42)
	r.set_controls_enabled(false); root.push_input(contact(true,false,P+Vector2.UP*100),true)
	r.set_controls_enabled(true); t=tick(r,t,1)
	check(r.charge==0.0 and r.state==&"surf","Pause and resume never replay a stale jump")
	var hud:=Button.new(); hud.position=Vector2(12,12); hud.size=Vector2(82,60); root.add_child(hud)
	root.push_input(contact(false,true,Vector2(40,35)),true); t=tick(r,t,45)
	root.push_input(contact(false,false,Vector2(120,35)),true); t=tick(r,t,1)
	check(r.charge==0.0 and r.state==&"surf","A GUI-owned click must not start a gameplay gesture")
	hud.free()
	for is_touch in [false,true]:
		r.return_to_beach(Vector3(0,0,9)); r.set_camera_heading(Vector3.FORWARD)
		root.push_input(contact(is_touch,true,P),true)
		root.push_input(drag(is_touch,P+Vector2.DOWN*90),true)
		t=tick(r,t,12)
		var actual_stride := r.velocity.normalized()
		root.push_input(contact(is_touch,false,P+Vector2.DOWN*90),true)
		t=tick(r,t,120)
		var nose := Vector3(-r.basis.z.x,0,-r.basis.z.z).normalized()
		check(r.state==&"walk" and r.velocity.length()<.001 and actual_stride.z>.95 and nose.dot(actual_stride)>.995,"Short reverse swipe must settle facing the last stride, not freeze facing sideways")
		# A chase camera may rotate with the rider. It never feeds back into a
		# continuous drag, but its latest frame is used after a true neutral.
		r.return_to_beach(Vector3(0,0,9)); r.set_camera_heading(Vector3.FORWARD)
		root.push_input(contact(is_touch,true,P),true)
		var short_span:=minf(root.get_visible_rect().size.x,root.get_visible_rect().size.y)*.048
		root.push_input(drag(is_touch,P+Vector2.RIGHT*short_span),true)
		t=tick(r,t,5)
		var short_drag:Vector3=r._to_world(r._gesture.steering)
		check(short_drag.x>.73 and absf(short_drag.z)<.001,"A short viewport drag steers strongly without a full swipe")
		r.set_camera_heading(Vector3.RIGHT)
		t=tick(r,t,9)
		var held_world:Vector3=r._to_world(r._gesture.steering)
		check(held_world.distance_to(short_drag)<.001,"Rotating chase camera cannot rotate the direction of a held thumb")
		root.push_input(drag(is_touch,P+Vector2.DOWN*90),true)
		t=tick(r,t,1)
		var sharply_redirected:Vector3=r._to_world(r._gesture.steering)
		check(sharply_redirected.x<-.95 and absf(sharply_redirected.z)<.001,"A deliberate sharp redirect after the chase turned follows the screen again")
		r.set_camera_heading(Vector3.BACK)
		root.push_input(drag(is_touch,P),true)
		t=tick(r,t,9)
		root.push_input(drag(is_touch,P+Vector2.UP*90),true)
		t=tick(r,t,1)
		var corrected:Vector3=r._to_world(r._gesture.steering)
		check(corrected.z>.95 and absf(corrected.x)<.001,"One pointer can re-anchor to the current camera after intentionally returning to centre")
		root.push_input(contact(is_touch,false,P+Vector2.UP*90),true)
	r.free()
	if faults.is_empty(): print("PASS viewport touch/mouse parity, secondary touch, cancel, focus, pause and GUI input ownership")
	quit(faults.size())
