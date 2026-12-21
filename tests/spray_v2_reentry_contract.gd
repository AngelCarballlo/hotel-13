extends SceneTree
# A detached curtain has two separate phenomena: spray in air, and a real impact on bulk water.
const FX := preload("res://water/v2/spray.gd")
const STEP := 1.0/60.0
const POINT := Vector3(3.0,.03,-13.0)
const CONTACT := Vector3(.3,-3.15,2.4)
const FLOW := Vector3(.67,0.0,.49)
var checks := 0
var failures := PackedStringArray()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures.append(why)

func phase(fx, amount: int) -> void:
	for i in amount:
		fx.step(STEP,Vector3.ZERO,Vector3.ZERO,0.0,0)

func hits(fx) -> Array:
	return fx.inspect(true).particles.filter(func(f: Dictionary) -> bool: return f.get("reentry",false))

func mean_x(patches: Array) -> float:
	var sum := 0.0
	for p in patches:
		sum += p.position.x
	return sum/maxi(1,patches.size())

func _run() -> void:
	var fx := FX.new()
	root.add_child(fx)
	fx.configure_water(func(_x:float,_z:float) -> float: return 0.0,
		func(_x:float,_z:float) -> Vector3: return FLOW)
	check(fx.has_method("emit_reentry"),"The physical re-entry signal has a separate local effect receiver")
	if failures.is_empty():
		for i in 95:
			fx.emit_break(Vector3(2,.6,-15),FLOW,2600.0)
			# One in the air; one departing from the wet surface; one with no impulse.
			fx.emit_reentry(POINT+Vector3.UP*2.0,CONTACT,1.56,55.0,.55)
			fx.emit_reentry(POINT,Vector3(0,2.0,0),1.56,55.0,.55)
			fx.emit_reentry(POINT,CONTACT,1.56,0.0,.55)
			phase(fx,1)
		check(fx.inspect().spawned[0]>0 and fx.inspect().reentry_spawned==0,
			"breakage in the air, a departing jet, or zero impulse cannot invent surface re-entry")
		fx.emit_reentry(POINT,CONTACT,1.50,38.0,.63)
		phase(fx,1)
		var fresh := hits(fx)
		check(fresh.size()>=2 and fresh.size()<=3,
			"one measured high-contact episode deposits a few local turbulent patches, not a row or an explosion")
		var anchored := not fresh.is_empty()
		var irregular := false
		for p in fresh:
			anchored = anchored and p.position.distance_to(POINT)<.75 and p.alpha<=.005 and p.age<.001
			irregular = irregular or p.position.distance_to(fresh[0].position)>.02
		check(anchored and irregular, "re-entry appears at its measured water contact, irregular and transparent to begin")
		phase(fx,23)
		var next := hits(fx)
		check(next.size()==fresh.size() and mean_x(next)>mean_x(fresh)+.08,
			"the surface imprint persists after the impulse and advects in actual water current")
		var bright := false
		for p in next: bright=bright or p.alpha>.10
		check(bright,"meeting real water spreads to a visible surface effect without a birth pop")
		var minted: int = fx.inspect().reentry_spawned
		for i in 140:
			phase(fx,1)
		check(fx.inspect().reentry_live==0 and fx.inspect().reentry_spawned==minted,
			"the footprint dissipates completely without a periodic tail")
		for i in 107:
			for j in 35:
				fx.emit_reentry(POINT+Vector3(j*.16,0,0),CONTACT,1.06,72.0,.82)
			phase(fx,1)
		var full: Dictionary=fx.inspect()
		check(full.reentry_live>0 and full.reentry_live<=16 and full.reentry_peak_tick<=3
			and full.capacity<=198 and full.meshes==2,
			"bounded impact packets reuse existing whitewater slots and two render batches")
		fx.step(STEP, Vector3(100.0,0.0,-20.0),Vector3.ZERO,0.0,1)
		check(fx.inspect().reentry_live>0, "recovering the board does not delete water left by a real impact")
	fx.free()
	_prove_near_contact_survives_busy_horizon()
	for why in failures:
		printerr("FAIL: ",why)
	print("V2 re-entry FX: ",checks," checks; ", "PASS" if failures.is_empty() else "FAIL")
	quit(0 if failures.is_empty() else 1)

func _prove_near_contact_survives_busy_horizon() -> void:
	var fx := FX.new()
	root.add_child(fx)
	fx.configure_water(func(_x:float,_z:float) -> float: return 0.0,
		func(_x:float,_z:float) -> Vector3: return FLOW)
	phase(fx,1)
	for i in 36:
		fx.emit_reentry(Vector3(38.0+i*.09,.03,-13.0),CONTACT,.91,47.0,.95)
		phase(fx,1)
	var existing := hits(fx).size()
	fx.emit_reentry(Vector3(1,.03,-4.0),CONTACT,1.10,44.0,1.09)
	phase(fx,1)
	var nearby := 0
	var still_distant := 0
	for p in hits(fx):
		if p.position.distance_to(Vector3(1,0,-4.0))<.8 and p.alpha<.005:
			nearby+=1
		elif p.position.x>36.0:
			still_distant+=1
	check(existing>0 and nearby>0 and still_distant==existing,
		"an actual nearby impact deposits new foam while earlier distant surf keeps its full fade")
	fx.free()
