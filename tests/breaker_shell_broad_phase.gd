extends SceneTree
## The boolean fast path must exactly match all nine original triangle cuts.
const Sheet := preload("res://water/v2/breaker.gd")
const Face := preload("res://tests/water_v2_breaker.gd").TravellingFace
const DT := 1.0 / 60.0

func _initialize() -> void:
	call_deferred("_compare")

func _compare() -> void:
	var face := Face.new()
	var sheet := Sheet.new()
	root.add_child(sheet)
	sheet.configure(face.sample,face.hint,-14.0,14.0,1.0)
	sheet.defer_draw = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 19841
	var tested := 0
	var hits := 0
	for tick in range(1,270):
		var t := tick * DT
		face.time = t
		sheet.advance(DT,t)
		if tick%5 != 0:
			continue
		for i in 400:
			var ix := rng.randi_range(0,sheet._sections.size()-2)
			var a := sheet._sections[ix]
			var b := sheet._sections[ix+1]
			var x := lerpf(a.x,b.x,rng.randf()) + rng.randf_range(-.45,.45)
			var radius: float = [0.0,0.055,0.14,0.22,0.42,0.72][i%6]
			var lead: float = [0.0,0.30,0.86,0.90][i%4]
			var z := rng.randf_range(minf(a.low_z,b.low_z)-.7,maxf(a.high_z,b.high_z)+.7)+maxf(0.0,a.c)*lead
			var q := rng.randi_range(0,a.inner.size()-1)
			var point := Vector3(x,a.inner[q].y+rng.randf_range(-.7,.7),z)
			var wanted := _full_triangle_test(sheet,point,t+lead,radius)
			var got := sheet.shell_contact(point,t+lead,radius)
			tested += 1
			hits += int(wanted)
			if got != wanted:
				printerr("Shell prefilter changed contact at ",point," radius=",radius," lead=",lead)
				sheet.free()
				quit(1)
				return
	print("Breaker broad phase: ", tested, " exact comparisons, ", hits, " actual contacts")
	sheet.free()
	quit(0 if hits>100 else 1)

func _full_triangle_test(sheet: Sheet, p: Vector3, sample_time: float, radius: float) -> bool:
	if sheet.breaker_strength(p.x)<Sheet.ACTIVE: return false
	var lead := clampf(sample_time-sheet._time,0.0,0.9)
	if lead > 0.0:
		var along := sheet._coordinate(p.x)
		var i := mini(sheet._sections.size()-2,floori(along))
		p.z -= maxf(0.0,lerpf(sheet._sections[i].c,sheet._sections[i+1].c,along-i))*lead
	for dx in [0.0,-.55*radius,.55*radius]:
		for dz in [0.0,-.73*radius,.73*radius]:
			var allowance := sqrt(maxf(0.0,radius*radius-dx*dx-dz*dz))+.003
			var cuts := sheet._crossings(p.x+dx,p.z+dz)
			for i in range(0,cuts.size()-1,2):
				if p.y>=cuts[i].y-allowance and p.y<=cuts[i+1].y+allowance:
					return true
	return false
