extends SceneTree
## A fast rail carries over a rounded crest without a jump input. A straight
## incline, flat water and slow paddling are not launch ramps.
const Rider := preload("res://prototype/analytic_surf_controller.gd")
const Wave := preload("res://water/v3/wave_field.gd")
const Bed := preload("res://water/v2/coast_bed.gd")

class Face extends RefCounted:
	var shape: String
	func _init(profile: String): shape = profile
	func sample_height(x: float, _z: float, _t: float) -> float:
		match shape:
			"crest": return 2.4 * exp(-x*x/16.)
			"incline": return .34*x
		return 0.
	func sample_normal(x: float, _z: float, _t: float) -> Vector3:
		var slope := -x*.30*exp(-x*x/16.) if shape == "crest" else (.34 if shape == "incline" else 0.)
		return Vector3(-slope, 1., 0.).normalized()
	func sample_velocity(_x: float, _z: float, _t: float) -> Vector3: return Vector3.ZERO
	func shell_contact(_p: Vector3, _t: float, _r: float) -> bool: return false

func trial(shape: String, speed: float, hz: int) -> Dictionary:
	var reef := shape == "reef"
	var f = Wave.new() if reef else Face.new(shape)
	var r := Rider.new()
	r.easy_handling = true
	r.set_wave_field(f)
	if reef:
		r.set_ground_height(Bed.height)
		# Use the open shoulder: the steep peak at x=0 spends nearly
		# all of the rail speed on the climb, so it is not a launch ramp
		# at this starting speed.
		r.place_on_board(Vector3(25., 0., -91.), Vector3.FORWARD, speed, 0.)
	else:
		r.set_ground_height(func(_x, _z): return -15.)
		r.place_on_board(Vector3(-7., 0., 0.), Vector3.RIGHT, speed, 0.)
	var flights := 0
	var landings := 0
	var highest := 0.
	var takeoff_y := 0.
	var arc := 0.
	var landing_speed := 0.
	var before: StringName
	for i in 4*hz:
		before = r.state
		var t := float(i+1)/hz
		r.advance(1./hz, t)
		if r.state == &"air":
			if before != &"air":
				flights += 1
				takeoff_y = r.position.y
			arc = maxf(arc, r.position.y - takeoff_y)
			highest = maxf(highest, r.position.y-f.sample_height(r.position.x,r.position.z,t))
		elif before == &"air" and r.state == &"surf":
			landings += 1
			landing_speed = Vector2(r.velocity.x, r.velocity.z).length()
	r.free()
	return {"flights":flights, "landings":landings, "clearance":highest, "arc":arc, "landing_speed":landing_speed}

func _initialize():
	var ok := true
	for hz in [30,60]:
		var crest := trial("crest", 10., hz)
		var flat := trial("flat", 10., hz)
		var ramp := trial("incline", 10., hz)
		var slow := trial("crest", 2., hz)
		var reef := trial("reef", 11., hz)
		print("%d Hz: open reef %s" % [hz, reef])
		ok = ok and reef.flights == 1 and reef.landings == 1 and reef.arc > .4 and reef.arc < 3.5 and reef.landing_speed > 3.
		print("%d Hz: crest=%s flat=%d ramp=%d slow=%d" % [hz,crest,flat.flights,ramp.flights,slow.flights])
		ok = ok and crest.flights==1 and crest.landings==1 and crest.clearance>.6
		ok = ok and flat.flights==0 and ramp.flights==0 and slow.flights==0
	quit(0 if ok else 1)
