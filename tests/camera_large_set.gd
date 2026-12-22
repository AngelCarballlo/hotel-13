extends SceneTree
# Move a real chase rig along alternating swells, not just a _composition() result.
const CAMERA = preload("res://presentation/chase_camera.gd")
var crest := 0.0
var failures := PackedStringArray()

func height_at(xz: Vector2) -> float:
	return crest * exp(-pow(xz.y / 12.0, 2))

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var cam := CAMERA.new()
	root.add_child(cam)
	cam.set_surface_height(height_at)
	cam.set_shell_probe(func(_p:Vector3, _r:float, _t:float) -> bool: return false)
	var previous := Vector3.ZERO
	var normal_boom := 0.0
	var giant_boom := 0.0
	var peak_rate := 0.0
	var min_torso := 1.0
	var max_giant_err := 0.0
	var normal_yaw := Vector2.ZERO
	var max_yaw := 0.0
	var anchor := Vector3.ZERO
	for i in 360:
		var t := i / 30.0
		crest = lerpf(3.0, 25.0, smoothstep(2.0, 5.0, t)) if t < 8.0 else lerpf(25.0, 3.0, smoothstep(8.0, 10.0, t))
		var pos := Vector3(t * 9.0, height_at(Vector2(t*9.0, -4.0)), -4.0)
		var dy := -2.0*pos.z/144.0*pos.y
		var rider_y := (pos.y - anchor.y)*30.0 if i>0 else 0.0
		anchor = pos
		cam.set_wave_context(0.0,Vector3(0,1,-dy).normalized())
		cam.set_rider_anchor(pos+Vector3.UP*.85)
		cam.advance(1.0/30,pos,Vector3(9,rider_y,0),&"surf",Vector3.RIGHT)
		var offset := cam.global_position-pos
		if i>29: peak_rate=maxf(peak_rate, offset.distance_to(previous)*30.0)
		previous=offset
		if i==55:
			normal_boom=Vector2(offset.x,offset.z).length()
			normal_yaw=Vector2(cam.basis.z.x,cam.basis.z.z).normalized()
		if t>5.5 and t<8:
			giant_boom=maxf(giant_boom, Vector2(offset.x,offset.z).length())
			max_giant_err=maxf(max_giant_err,absf(cam.global_basis.x.y))
			var view := cam.get_viewport().get_visible_rect().size
			var foot := cam.unproject_position(pos)
			var head := cam.unproject_position(pos+Vector3.UP*1.65)
			min_torso=minf(min_torso,absf(head.y-foot.y)/view.y)
			max_yaw=maxf(max_yaw,absf(normal_yaw.angle_to(Vector2(cam.basis.z.x,cam.basis.z.z).normalized())))
			if not Rect2(Vector2.ZERO,view).has_point(foot) or not Rect2(Vector2.ZERO,view).has_point(head):
				failures.append("Feet or head outside frame"); break
	if giant_boom < normal_boom+1.15: failures.append("No additional pilot view on a giant face")
	if min_torso < .13: failures.append("Surfer too small")
	if peak_rate > 12.0: failures.append("Boom snaps across changes of set")
	if max_giant_err>.001: failures.append("Bank angle leaked into horizon")
	if max_yaw > deg_to_rad(4): failures.append("Changing swell redirects camera-relative input")
	print("Open face: ordinary boom %.2fm, giant %.2fm, surfer %.1f%% viewport height, peak relative motion %.2fm/s, heading shift %.2f degrees" % [normal_boom,giant_boom,100*min_torso,peak_rate,rad_to_deg(max_yaw)])
	cam.set_wave_context(0.0,Vector3.UP)
	crest=0.
	var rider:=Vector3.ZERO
	var distances: Array[float]=[]
	var lenses: Array[float]=[]
	var largest_step:=0.
	var prior_eye:=Vector3.ZERO
	var far_resets:=0
	if not cam.has_method("set_zoom_factor"):
		failures.append("Pause preference has no camera receiver")
	else:
		for factor:float in [.55,1.,3.]:
			cam.set_zoom_factor(factor)
			for k in 200:
				rider+=Vector3.RIGHT*.3
				cam.set_rider_anchor(rider+Vector3.UP*.85)
				cam.advance(1./30.,rider,Vector3.RIGHT*9.,&"surf",Vector3.RIGHT)
				var eye:Vector3=cam.global_position-rider
				if k>0 and prior_eye!=Vector3.ZERO:
					largest_step=maxf(largest_step,eye.distance_to(prior_eye))
				if factor>2 and k>120 and eye.length()<10.:far_resets+=1
				prior_eye=eye
			distances.append(cam.global_position.distance_to(rider))
			lenses.append(cam.fov)
		if distances[2]<distances[1]*2.65 or distances[0]>distances[1]*.70:
			failures.append("Zoom changes a label but not boom distance")
		if far_resets>0 or largest_step>0.8 or absf(lenses[0]-lenses[2])>.01:
			failures.append("Zoom jumps, resets at distance, or crops the lens")
		print("User zoom near / default / far ",distances," m; FOV ",lenses," maximum step ",largest_step)
		# Beyond the old 18m respawn threshold a slow turn must continue, not reset.
		crest=25.
		rider.y=25.
		var minimum_boom:=INF
		for k in 240:
			rider.z=0.
			cam.set_rider_anchor(rider+Vector3.UP*.85)
			cam.advance(1./30.,rider,Vector3.ZERO,&"surf",Vector3.RIGHT)
			if k>160:minimum_boom=minf(minimum_boom,cam.global_position.distance_to(rider))
		if minimum_boom<19.:failures.append("Far boom on a giant was mistaken for a teleport")
		print("Far giant boom ",minimum_boom," m")
	for failure in failures: printerr("FAIL: ",failure)
	cam.free()
	quit(0 if failures.is_empty() else 1)
