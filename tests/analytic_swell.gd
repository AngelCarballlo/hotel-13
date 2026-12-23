extends SceneTree
# The board runs on the bulk face; the pitching sheet and air under it are separate.
const Field := preload("res://water/v3/wave_field.gd")
const Bed := preload("res://water/v2/coast_bed.gd")

func _initialize() -> void:
	var field := Field.new()
	var normals := 0.0
	for k in 7:
		var low := INF
		var high := -INF
		var t := (17.0+k*54.0)/5.1
		for i in range(-120,121):
			var h := field.sample_height(0,-22.0+i*0.1,t)
			low = minf(low,h)
			high = maxf(high,h)
		if k==3:
			if high-low<20.0 or high-low>30.0:
				return _fail("large set outside 20–30 m")
		else:
			normals += high-low
	if normals/6.0<10.0 or normals/6.0>12.0:
		return _fail("normal wave face is not 10–12 m on average")
	var hollow := 0
	for seconds in 60:
		if field.sample_height(0,20.5,seconds)>=Bed.height(0,20.5):
			return _fail("spawn beach flooded")
		for x:float in [-15.,0.,15.]:
			for z in range(-55,0):
				if field.sample_height(x,z,seconds)<Bed.height(x,z)-.001:
					return _fail("surface fell through surveyed seabed")
			var tip := field.lip_at(x,.55,seconds)
			var toe := field.lip_at(x,1.,seconds)
			var h := field.sample_height(x,tip.z,seconds)
			if tip.z<=toe.z+.45 or tip.y<=h+.7:
				continue
			var pocket := Vector3(x,lerpf(h,tip.y,.45),tip.z)
			if not field.shell_contact(tip,seconds,.045) or field.shell_contact(pocket,seconds,.025):
				return _fail("missing roof or filled hollow")
			hollow+=1
			var line:=field.ride_line(x,tip.z,seconds)
			if line.is_finite():
				var floor_y:=field.sample_height(x,line.x,seconds)
				var eye:=Vector3(x,floor_y+1.,line.x)
				if field.tube_amount(eye+Vector3.UP*30.,seconds)>0.:
					return _fail("tube indicated in open sky")
				if field.tube_amount(eye,seconds)>.5 and field.shell_contact(eye,seconds,.05):
					return _fail("pocket is inside solid water")
	if hollow<45:
		return _fail("no sustained pocket on centre and shoulders")
	print("PASS analytic swell: grounded shore, normal/giant heights, physical hollow in ", hollow, " sections")
	quit()

func _fail(reason:String) -> void:
	push_error(reason)
	quit(1)
