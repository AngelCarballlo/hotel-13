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
		var t := (Field.REEF-Field.FIRST+k*Field.PERIOD)/Field.SPEED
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
	# The shoulders peel later than the peak, but even a giant must spill
	# before the wading strip. No upright sheet on the sand or inside the swash.
	for i in 148:
		var t:=float(i)*.5
		for x in range(-96,97,8):
			for neighbour in [-1,0,1]:
				var lip:=field.lip_at(x,.55,t,neighbour)
				if lip.z> -6. and lip.y-field.sample_height(x,lip.z,t)>.75:
					return _fail("breaker roof over inner swash or dry sand")
	var hollow := 0
	var free_edges:=0
	for seconds in 60:
		if field.sample_height(0,20.5,seconds)>=Bed.height(0,20.5):
			return _fail("spawn beach flooded")
		for x:float in [-15.,0.,15.]:
			for z in range(-55,0):
				if field.sample_height(x,z,seconds)<Bed.height(x,z)-.001:
					return _fail("surface fell through surveyed seabed")
			for offset:int in [-1,0,1]:
				var tip := field.lip_at(x,.55,seconds,offset)
				for phase:float in [.65,.75,.85,.95]:
					var s:=field.lip_at(x,phase,seconds,offset)
					if s.z>tip.z:tip=s
				var toe := field.lip_at(x,1.,seconds,offset)
				var h := field.sample_height(x,tip.z,seconds)
				if toe.y-field.sample_height(x,toe.z,seconds)>1. and toe.z-field.lip_at(x,0.,seconds,offset).z>1.:
					free_edges+=1
				if tip.z<=toe.z+.45 or tip.y<=h+.7:
					continue
				# The free falling lip can occupy the space directly beneath its own
				# nose. Measure the hollow *behind* the nose, under the upper arc.
				var roof:=field.lip_at(x,.34,seconds,offset)
				var pocket_floor:=field.sample_height(x,roof.z,seconds)
				var pocket := Vector3(x,lerpf(pocket_floor,roof.y,.45),roof.z)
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
	if free_edges<8: return _fail("whole breaking front already drapes to the sea")
	if hollow<45:
		return _fail("no sustained pocket on centre and shoulders")
	# At least three successive surfable headlands in either direction.
	# Each remote rail must pass below a real overhang, not just another bump.
	for side:float in [-1.,1.]:
		for bank in range(1,4):
			var x:=side*176.*bank
			var open_seconds:=0
			for i in 32:
				var at:=field.lip_at(x,0.,i)
				var line:=field.ride_line(x,at.z,i)
				if line.is_finite() and field.tube_amount(Vector3(x,field.sample_height(x,line.x,i)+.9,line.x),i)>.4:
					open_seconds+=1
				var seam:=x+88.
				var a:=field.sample_normal(seam-.01,-22.,i)
				var b:=field.sample_normal(seam+.01,-22.,i)
				if a.distance_to(b)>.012 or absf(field.sample_height(seam-.01,-22.,i)-field.sample_height(seam+.01,-22.,i))>.025:
					return _fail("discontinuous water at reef turnaround")
			if open_seconds<5: return _fail("no repeatable surf outside starting reef")
	print("PASS analytic swell: grounded shore, normal/giant heights, physical hollow in ", hollow, " sections")
	quit()

func _fail(reason:String) -> void:
	push_error(reason)
	quit(1)
