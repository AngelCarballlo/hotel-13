extends SceneTree
const Rider := preload("res://prototype/analytic_surf_controller.gd")

class Face extends RefCounted:
	var slope := 0.0
	var hits := false
	func sample_height(x: float, _z: float, _t: float) -> float: return slope*x
	func sample_normal(_x:float, _z:float, _t:float) -> Vector3: return Vector3(-slope,1,0).normalized()
	func sample_velocity(_x:float, _z:float, _t:float) -> Vector3: return Vector3.ZERO
	func shell_contact(_p:Vector3,_t:float,_r:float) -> bool: return hits

func _initialize(): call_deferred("_run")

func make(field):
	var r=Rider.new()
	r.easy_handling=true
	r.set_wave_field(field)
	r.set_ground_height(func(_x,z):return .25*z)
	return r

func trial(slope:float,turn:float,hz:int, jump:=false) -> Dictionary:
	var f=Face.new(); f.slope=slope
	var r=make(f)
	r.place_on_board(Vector3(0,0,-80),Vector3.RIGHT,7,0)
	var dt:=1.0/hz
	var span:=Vector2(400,800);var touch:=Vector2(200,350)
	r.begin_pointer(1,touch,span);r.drag_pointer(1,touch+Vector2(turn*140,0))
	var high:=0.0;var depth:=0.0;var flights:=0
	var riding:=false
	for i in range(3*hz):
		if jump and i==int(.60*hz):
			r.end_pointer(1,touch+Vector2(45,-25))
			r.ollie(.65) # Scripted fixture, not a player binding.
		r.advance(dt,(i+1)*dt)
		var dy:float=r.position.y-f.sample_height(r.position.x,r.position.z,0.)
		high=maxf(high,dy);depth=minf(depth,dy)
		if r.state==&"air" and not riding: flights+=1
		riding=r.state==&"air"
	var out={"speed":Vector2(r.velocity.x,r.velocity.z).length(),"z":r.position.z+80,"high":high,"depth":depth,"flights":flights,"state":r.state}
	r.free();return out

func check_breaker(hz:int) -> bool:
	var f=Face.new();var r=make(f)
	r.place_on_board(Vector3(0,0,-80),Vector3.RIGHT,7,0)
	f.hits=true
	for i in range(roundi(.23*hz)): r.advance(1./hz,float(i+1)/hz)
	var washed=r.state==&"wipeout"
	f.hits=false
	for i in range(hz): r.advance(1./hz,.23+float(i+1)/hz)
	var recovered=r.state==&"surf"
	r.return_to_beach(Vector3(0,0,2))
	var walk=r.state==&"walk" and r.velocity.length()<.01
	r.free();return washed and recovered and walk

func _run():
	var okay:=true
	for hz in [30,60]:
		var up=trial(.18,0,hz);var down=trial(-.18,0,hz);var left=trial(0,-.8,hz);var right=trial(0,.8,hz);var fly=trial(0,0,hz,true)
		var f=Face.new();var r=make(f);r.return_to_beach(Vector3(0,0,2));var first:=-1.
		r.begin_pointer(1,Vector2(200,400),Vector2(400,800));r.drag_pointer(1,Vector2(200,240))
		for i in range(8*hz):
			r.advance(1./hz,float(i+1)/hz)
			if r.state==&"surf":first=float(i+1)/hz;break
		r.free()
		print(hz,"Hz up/down ",up.speed,"/",down.speed," left/right ",left.z,"/",right.z," jump ",fly," first surf ",first)
		okay=okay and check_breaker(hz) and down.speed>up.speed+2 and left.z*right.z < -2 and fly.flights==1 and fly.high>1.3 and fly.depth>-.15 and fly.state==&"surf" and first>0 and first<4
	quit(0 if okay else 1)
