extends SceneTree
# When the recovery timer expires with a giant face above/below the board,
# don't snap to its top or a remembered spot. Both trajectories really return.
const Rider:=preload("res://rider/surf_controller.gd")
const Sea:=preload("res://tests/surf_jump_landing.gd").Sea
func _initialize()->void:call_deferred("run")
func wipeout(y:float,hz:int)->Dictionary:
	var sea:=Sea.new()
	var r:=Rider.new();root.add_child(r)
	r.set_wave_field(sea);r.enable_physical_water(sea.layers)
	r.set_ground_height(func(_x:float,_z:float)->float:return -40.)
	r.place_on_board(Vector3(0,0,-28),Vector3.RIGHT,3.8,0.)
	r._begin_fall(0,3.8,0.0,"lip");r.position.y=y
	r._fall_elapsed=Rider.FALL_TIME-.005
	var t:=0.;var peak_step:=0.;var ret_time:=-1.;var max_body_separation:=0.
	for i in 12*hz:
		t+=1.0/hz
		var prev:=r.position
		r.advance(1.0/hz,t)
		var step:=r.position.distance_to(prev);peak_step=maxf(peak_step,step)
		if r.state!=&"wipeout":
			ret_time=t
			max_body_separation=absf(r.position.y-sea.sample_height(r.position.x,r.position.z,t))
			break
	var m:={"hz":hz,"y":y,"peak_step":peak_step,"seconds":ret_time,"gap":max_body_separation}
	r.free();return m
func run()->void:
	var ok:=true
	for hz in [30,60]:
		for y:float in [-8.,10.]:
			var m:=wipeout(y,hz)
			print("LOCAL REMOUNT ",m)
			ok=ok and m.peak_step*hz<21. and m.seconds>.5 and m.seconds<10. and m.gap<.35
	quit(0 if ok else 1)
