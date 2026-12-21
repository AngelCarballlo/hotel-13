extends SceneTree

const S := preload("res://water/v2/coastal_state.gd")
func _initialize()->void:
	var baseline:=S.new()
	var impacted:=S.new()
	if not impacted.has_method("queue_reentry"):
		printerr("no coherent path from the incoming jet to the coastal bulk")
		quit(1)
		return
	var ok:=baseline.reset() and impacted.reset()
	for i in 12:
		ok = baseline.step() and impacted.step() and ok
	var x := 0.0
	var z := -31.0
	var y := impacted.face_at(x,z).x
	var valid_point := Vector3(x,y,z)
	var speed := Vector3(0.0,-2.6,4.0)
	ok = not impacted.queue_reentry(valid_point+Vector3.UP*0.25,speed,0.65,2000.0,0.44) and ok
	ok = not impacted.queue_reentry(valid_point,Vector3.UP,0.65,2000.0,0.44) and ok
	ok = not impacted.queue_reentry(Vector3(x,2.1,30.0),speed,0.65,2000.0,0.44) and ok
	ok = impacted.queue_reentry(valid_point,speed,0.65,2000.0,0.44) and ok
	ok = ok and baseline.face_at(x,z).is_equal_approx(impacted.face_at(x,z))
	var peak := 0.0
	var integral := 0.0
	var abs_integral := 0.0
	var far := 0.0
	for i in 76:
		ok = baseline.step() and impacted.step() and ok
	for z_i in range(-126,-2):
		var zz := float(z_i)*S.DZ
		var bh := baseline.face_at(x,zz).x
		var ih := impacted.face_at(x,zz).x
		var v := ih-bh
		peak = maxf(peak,absf(v))
		integral += v*S.DZ
		abs_integral += absf(v)*S.DZ
		if absf(zz-z)>10.0:
			far = maxf(far,absf(v))
	print("reentry bulk: peak %.8f m, relative volume imbalance %.6f, remote %.8f m" % [peak,absf(integral)/maxf(abs_integral,1e-8),far])
	ok = ok and peak > 0.0007 and far < 0.0003 and absf(integral)<0.02*abs_integral
	quit(0 if ok else 1)
