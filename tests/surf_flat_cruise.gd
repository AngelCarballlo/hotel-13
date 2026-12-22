extends SceneTree
# Same gestures in a calm, deep pool at both shipping physics rates. No assistance
# from the wave field; displacement, upright time and braking are rider outcomes.
const Rider := preload("res://rider/surf_controller.gd")
const Sea := preload("res://tests/surf_jump_landing.gd").Sea
const HAND := Vector2(280,260)

func _initialize() -> void: call_deferred("_run")

func ride(hz:int,turn_without_lifting:bool) -> Dictionary:
	var sea := Sea.new()
	sea.energy = 0.0
	var r := Rider.new()
	r.set_wave_field(sea); r.enable_physical_water(sea.layers)
	r.set_ground_height(func(_x:float,_z:float) -> float: return -20.0)
	root.add_child(r)
	r.position=Vector3(0,0,-12); r.state=&"swim"
	r.set_camera_heading(Vector3.FORWARD)
	r.begin_pointer(1,HAND,Vector2(800,600)); r.drag_pointer(1,HAND+Vector2.UP*145)
	var stats := {"paddle":0.0,"glide":0.0,"cruise_s":0.0,"peak":0.0,"braked":0.0,"idle":0.0,"unwanted_pop":false,"air":false}
	for tick in range(32*hz):
		if tick==hz*4:
			stats.paddle=-r.velocity.z
			if not turn_without_lifting:
				r.end_pointer(1,HAND+Vector2.UP*145)
				r.begin_pointer(1,HAND,Vector2(800,600)); r.drag_pointer(1,HAND+Vector2.UP*145)
		if turn_without_lifting and tick>=hz*4 and tick<hz*5:
			var angle:=deg_to_rad(90.0)*clampf((tick-hz*4.0)/(hz*.6),0.0,1.0)
			r.drag_pointer(1,HAND+Vector2.UP.rotated(angle)*145.0)
		if tick==hz*24:
			stats.glide=r.velocity.x if turn_without_lifting else -r.velocity.z
			r.drag_pointer(1,HAND+(Vector2.LEFT if turn_without_lifting else Vector2.DOWN)*145)
		if tick==hz*25:
			stats.braked=Vector2(r.velocity.x,r.velocity.z).length()
			r.end_pointer(1,HAND+(Vector2.LEFT if turn_without_lifting else Vector2.DOWN)*145)
		r.advance(1.0/hz,(tick+1.0)/hz)
		if tick<hz*4 and r.state==&"surf": stats.unwanted_pop=true
		if tick>=hz*4 and tick<hz*24 and r.state==&"surf": stats.cruise_s+=1.0/hz
		if r.state==&"air": stats.air=true
		stats.peak=maxf(stats.peak,Vector2(r.velocity.x,r.velocity.z).length())
	stats.idle=Vector2(r.velocity.x,r.velocity.z).length()
	r.free()
	return stats

func _run() -> void:
	var ok := true
	for hz in [30,60]:
		for turn:bool in [false,true]:
			var m:=ride(hz,turn)
			print("FLAT ",hz," Hz, turn without lifting ",turn,": ",m)
			ok = ok and m.paddle>4.3 and m.glide>5.0 and m.cruise_s>18 and m.peak<8.5 and m.braked<m.glide*.8 and m.idle<1.6 and not m.unwanted_pop and not m.air
	quit(0 if ok else 1)
