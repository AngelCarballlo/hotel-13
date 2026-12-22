extends SceneTree
# Controlled travelling face, 0.36 maximum slope, deep-water period increasing
# with H, documented crest-to-trough height. Horizontal flow is orbital; normal
# kinematics w=dh/dt+u*dh/dz make the surface and impact response agree.
const Rider=preload("res://rider/surf_controller.gd")
class Sea:
	var a:=5.5
	var z0:=-65.0
	func k()->float: return .36/a
	func om()->float: return sqrt(9.81*k())
	func phase(z:float,t:float)->float: return k()*(z-z0)-om()*t+.50
	func sample_height(_x:float,z:float,t:float)->float: return a*cos(phase(z,t))
	func sample_normal(_x:float,z:float,t:float)->Vector3: return Vector3(0,1,a*k()*sin(phase(z,t))).normalized()
	func sample_velocity(_x:float,z:float,t:float)->Vector3:
		var theta:=phase(z,t)
		var u:=a*om()*cos(theta)
		return Vector3(0,a*om()*sin(theta)-u*a*k()*sin(theta),u)
	func wave_energy(_x:float,_z:float,_t:float)->float:return .76
	func tube_amount(_p:Vector3,_t:float)->float:return 0.0
	func layers(p:Vector3,t:float)->Array[Dictionary]:return [{"is_bulk":true,"top_y":sample_height(p.x,p.z,t),"bottom_y":-INF,"normal":sample_normal(p.x,p.z,t),"velocity":sample_velocity(p.x,p.z,t)}]

func _initialize()->void:call_deferred("run")
func probe(height:float,hz:int,with_jump:bool)->Dictionary:
	var s:=Sea.new();s.a=height*.5
	var r:=Rider.new();root.add_child(r)
	r.set_wave_field(s);r.enable_physical_water(s.layers);r.set_ground_height(func(_x:float,_z:float)->float:return -70.)
	r.haptics_enabled=false
	r.place_on_board(Vector3(0,0,s.z0),Vector3.RIGHT,8.,0.);r.set_camera_heading(Vector3.RIGHT)
	var m={"height":height,"hz":hz,"jump":with_jump,"surf_s":0.0,"fall":"","cruise_under":0.,"forward":0.,"max_step":0.,"launch":false,"land":"","speed_peak":0.0,"air_peak":0.0}
	var t:=0.
	var old:=r.position
	var hand:=Vector2(200,190)
	r.begin_pointer(1,hand,Vector2(800,600));r.drag_pointer(1,hand+Vector2.UP*135)
	for i in 12*hz:
		if i==hz*2 and with_jump:
			r.end_pointer(1,hand+Vector2.UP*135);r.begin_pointer(1,hand,Vector2(800,600))
		if i==roundi(hz*2.9) and with_jump:
			r.drag_pointer(1,hand+Vector2.UP*135);r.end_pointer(1,hand+Vector2.UP*135)
		if i==roundi(hz*4.6) and with_jump:
			r.begin_pointer(1,hand,Vector2(800,600));r.drag_pointer(1,hand+Vector2.UP*135)
		t+=1.0/hz;r.advance(1.0/hz,t)
		if not r.position.is_finite() or not r.velocity.is_finite(): m.fall="nonfinite";break
		m.max_step=maxf(m.max_step,r.position.distance_to(old));old=r.position
		var depth:=s.sample_height(r.position.x,r.position.z,t)-r.position.y
		m.speed_peak=maxf(m.speed_peak,Vector2(r.velocity.x,r.velocity.z).length())
		if r.state==&"surf":
			m.surf_s+=1.0/hz
			m.cruise_under=maxf(m.cruise_under,depth)
		if r.state==&"air":m.air_peak=maxf(m.air_peak,-depth)
		if r.state==&"wipeout":
			m.fall=r.last_landing.reason
			break
	m.launch=not r.last_takeoff.is_empty()
	m.land=r.last_landing
	m.forward=r.position.x
	r.free();return m
func run() -> void:
	var ok := true
	for height:float in [11.,24.]:
		for hz:int in [30,60]:
			for jump:bool in [false,true]:
				var m := probe(height,hz,jump)
				print("Travelling face: ",m)
				ok = ok and m.fall == "" and m.surf_s > 9.5 and m.forward > 42.0 and m.max_step * hz < 16.0
				ok = ok and m.launch == jump and m.cruise_under < (.17 if height < 12 else .24)
				if jump: ok = ok and m.land.get("clean",false) and m.air_peak > .75
	quit(0 if ok else 1)
