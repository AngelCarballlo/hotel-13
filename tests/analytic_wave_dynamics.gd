extends SceneTree
# Moving-water derivatives, direction of travel of the pocket and available
# headroom are all measured against positions (metres, seconds).
const Field := preload("res://water/v3/wave_field.gd")
const DT := .002
const DS := .02

func _initialize() -> void:
	var field := Field.new()
	var worst_rate := 0.
	var worst_slope := 0.
	var worst_line := 0.
	var roofs := 0
	var lines := 0
	for tick in 128:
		var t := .173 + tick * .57
		for x:float in [-134.,-43.,-4.,9.,33.,66.,150.]:
			for z:float in [-102.,-56.,-37.,-28.,-21.,-18.,-7.,-1.,-.1,0.,.4,6.,20.]:
				var s := field.sample_surface(x,z,t)
				var n:Vector3 = s.n
				var v:Vector3 = s.v
				if not (v.is_finite() and n.is_normalized() and n.y>0.):
					return _fail("Invalid surface sample")
				if absf(s.h-field.sample_height(x,z,t))>.0001 or v.distance_to(field.sample_velocity(x,z,t))>.0001:
					return _fail("Inconsistent packed sample")
				var ht := (field.sample_height(x,z,t+DT)-field.sample_height(x,z,t-DT))/(2.*DT)
				var hx := (field.sample_height(x+DS,z,t)-field.sample_height(x-DS,z,t))/(2.*DS)
				var hz := (field.sample_height(x,z+DS,t)-field.sample_height(x,z-DS,t))/(2.*DS)
				worst_rate = maxf(worst_rate,absf(v.dot(n)/n.y-ht))
				worst_slope = maxf(worst_slope,n.distance_to(Vector3(-hx,1.,-hz).normalized()))

			var id := field._id(x,Field.REEF,t)
			var ca := field._crest(x,t,id)
			var line := field.ride_line(x,ca.x,t)
			if not line.is_finite(): continue
			lines += 1
			var dx := (field._ride_z(x+DS,t,id)-field._ride_z(x-DS,t,id))/(2.*DS)
			var speed := (field._ride_z(x,t+DT,id)-field._ride_z(x,t-DT,id))/(2.*DT)
			worst_line = maxf(worst_line,line.distance_to(Vector3(field._ride_z(x,t,id),dx,speed)))
			var roof := field.tube_roof(x,line.x,t)
			var floor_y := field.sample_height(x,line.x,t)
			if not is_finite(roof) or roof-floor_y<2.: continue
			roofs += 1
			if field.tube_amount(Vector3(x,roof+.1,line.x),t)>0.:
				return _fail("Tube effect above a breaking lip")
			if field.tube_amount(Vector3(x,floor_y+1.,line.x),t)<=0.:
				return _fail("Missing tube beneath a visible lip")
			if is_finite(field.tube_roof(x,ca.x-1.,t)):
				return _fail("Roof behind a crest")

	print("analytic_wave_dynamics: rate %.5f, normal %.5f, line %.5f, %d lines / %d roofs" % [worst_rate,worst_slope,worst_line,lines,roofs])
	if lines<90 or roofs<30 or worst_rate>.05 or worst_slope>.02 or worst_line>.012:
		return _fail("Wave derivatives or hollow coverage out of tolerance")
	quit(0)

func _fail(reason:String) -> void:
	push_error(reason)
	quit(1)
