extends SceneTree
# Physical controller, viewport touches and a controlled moving liquid slope.
# No teleport after takeoff; observe descent, impact, ridden board and wipeout.
const Rider := preload("res://rider/surf_controller.gd")
const STEP := 1.0/60.0
const POINT := Vector2(240,260)

class Sea:
	var slope := 0.0
	var energy := .10
	func sample_height(x:float,_z:float,t:float) -> float: return slope*x + .04*sin(t)
	func sample_normal(_x:float,_z:float,_t:float) -> Vector3: return Vector3(-slope,1,0).normalized()
	func sample_velocity(_x:float,_z:float,t:float) -> Vector3: return Vector3(0,.04*cos(t),0)
	func wave_energy(_x:float,_z:float,_t:float) -> float: return energy
	func tube_amount(_p:Vector3,_t:float) -> float: return 0.0
	func layers(p:Vector3,t:float) -> Array[Dictionary]:
		return [{"bottom_y":-INF,"top_y":sample_height(p.x,p.z,t),"normal":sample_normal(p.x,p.z,t),"velocity":sample_velocity(p.x,p.z,t),"is_bulk":true}]

func _initialize() -> void: call_deferred("run")

func measure(slope:float, hold:float, speed:float, option:=0) -> Dictionary:
	var sea := Sea.new()
	sea.slope=slope
	sea.energy=.83 if slope>.005 else .10
	var r := Rider.new()
	r.set_wave_field(sea)
	r.set_ground_height(func(_x:float, _z:float) -> float: return -25.0)
	r.enable_physical_water(sea.layers)
	r.haptics_enabled=false
	root.add_child(r)
	r.place_on_board(Vector3(0,0,-35),Vector3.RIGHT,speed,0.0)
	r.set_camera_heading(Vector3.RIGHT)
	var entries: Array = []
	r.water_entry.connect(func(_point,incident,impulse,flight): entries.append([incident,impulse,flight]))
	var dt := STEP*2.0 if "compact" in OS.get_cmdline_user_args() else STEP
	var time := 0.0
	touch(true,POINT)
	for i in roundi(hold/dt):
		time+=dt
		r.advance(dt,time)
	var start_y := r.position.y
	var apex := start_y
	var depth := 0.0
	var max_contact_jump := 0.0
	var landing := {}
	var exit_velocity := Vector3.ZERO
	var jump := false
	var flight := 0.0
	drag(POINT+Vector2.UP*100.0)
	touch(false,POINT+Vector2.UP*100.0)
	for n in roundi(2.5/dt):
		if n==2 and option>0:
			touch(true,POINT)
			var direction := Vector2.RIGHT if option == 1 else Vector2.DOWN
			drag(POINT+direction*104.0)
		var prev := r.position.y
		time+=dt
		r.advance(dt,time)
		if r.state==&"air":
			jump=true
			flight+=dt
			apex=maxf(apex,r.position.y)
		elif jump:
			if landing.is_empty():
				landing=r.last_landing.duplicate()
				exit_velocity=r.velocity
			if flight<1.6:
				depth=maxf(depth,sea.sample_height(r.position.x,r.position.z,time)-r.position.y)
				max_contact_jump=maxf(max_contact_jump,absf(r.position.y-prev))
	touch(false,POINT)
	var tangential_retention := 0.0
	if not entries.is_empty():
		var normal:=sea.sample_normal(0,0,time)
		tangential_retention = exit_velocity.slide(normal).length()/maxf(.001,(entries[0][0] as Vector3).slide(normal).length())
	var stats := {"tangent_retained":tangential_retention,"jump":jump,"height":apex-start_y,"flight":flight,"depth":depth,"max_contact_jump":max_contact_jump,"takeoff":r.last_takeoff.duplicate(),"landing":landing,"entries":entries}
	r.free()
	return stats

func run() -> void:
	var partial := measure(0.0,.48,7.8)
	var full := measure(0.0,.91,7.8)
	var ramp := measure(.105,.91,7.8)
	var transverse := measure(0.0,.91,7.8,1)
	var tail := measure(0.0,.91,7.8,2)
	var crawl := measure(0.0,.91,.32)
	print("PARTIAL ",partial,"\nFULL ",full,"\nRAMP ",ramp,"\nTRANSVERSE ",transverse,"\nTAIL ",tail,"\nCRAWL ",crawl)
	var ok: bool = partial.jump and full.jump and full.height>.97 and full.height>partial.height*2
	ok=ok and ramp.height>full.height+.35 and ramp.flight>full.flight
	ok=ok and full.depth<.12 and ramp.depth<.17 and ramp.entries.size()==1 and full.landing.get("clean",false) and full.entries.size()==1
	ok=ok and full.tangent_retained>.86 and ramp.tangent_retained>.80 and full.max_contact_jump<.16
	ok=ok and not transverse.landing.get("clean",true) and transverse.entries.size()==1 and not crawl.jump
	# A charged aerial gives the board time to reach a genuine tail-first
	# angle, distinct from the sideways case. It cannot count as clean.
	ok=ok and tail.jump and tail.landing.get("alignment", 1.0)<-.65
	ok=ok and not tail.landing.get("clean",true) and tail.entries.size()==1
	quit(0 if ok else 1)

func touch(down:bool,p:Vector2) -> void:
	var e:=InputEventScreenTouch.new()
	e.position=p;e.index=0;e.pressed=down
	root.push_input(e,true)
func drag(p:Vector2) -> void:
	var e:=InputEventScreenDrag.new()
	e.position=p;e.index=0
	root.push_input(e,true)
