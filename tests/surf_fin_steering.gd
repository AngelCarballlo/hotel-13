extends SceneTree
# Loaded fins must carve, not let the board rotate in place and ride tail-first.
const Controller := preload("res://rider/surf_controller.gd")
const PhysicsTest := preload("res://tests/surf_physical_water.gd")
const DT := 1.0/60
func _initialize(): call_deferred("_run")
func _run():
	var ok := true
	for hand in [-1,1]:
		var sea := PhysicsTest.Pond.new()
		var r := Controller.new()
		root.add_child(r)
		r.set_wave_field(sea); r.enable_physical_water(sea.layers)
		r.place_on_board(Vector3(0,0,-30),Vector3.FORWARD,6.0,0)
		var gesture := Vector2(90.0*hand,57.0)
		var origin:=Vector2(470,270)
		r.begin_pointer(1,origin, Vector2(960,540))
		r.drag_pointer(1,origin+gesture)
		var peak := 0.0
		var loaded_ticks := 0
		var broadside_ticks := 0
		var carve := 0.0
		var free_drift := 0.0
		for i in 168:
			if i==108: r.end_pointer(1,origin+gesture)
			r.advance(DT,(i+1)*DT)
			var travel := Vector3(r.velocity.x-sea.flow_x,0,r.velocity.z)
			if r.state==&"surf" and r.physical_wetted_fraction>.06 and travel.length()>1.4:
				var nose := Vector3(-r.basis.z.x,0,-r.basis.z.z).normalized()
				var slip := rad_to_deg(nose.angle_to(travel))
				peak=maxf(peak,slip);loaded_ticks+=1
				if slip>35.0:broadside_ticks+=1
				if i<108:carve=maxf(carve,travel.normalized().x*hand)
				elif i>144:free_drift=maxf(free_drift,slip)
		print("Rail ",hand,": wet samples ",loaded_ticks,"; >35° ",broadside_ticks,"; max yaw ",peak,", directional response ",carve,", late coast ",free_drift)
		ok=ok and loaded_ticks>=90 and broadside_ticks<=2 and peak<45 and carve>.50 and free_drift<10
		r.free()
	quit(0 if ok else 1)
