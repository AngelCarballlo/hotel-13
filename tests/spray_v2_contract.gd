extends SceneTree
# An effects system only: game physics supplies events and contacts, never a shader clock.
const FX_PATH := "res://water/v2/spray.gd"
const STEP := 1.0 / 60.0
const CREST := 0
const RAIL := 1
const WHITE := 2
const WAKE := 3

var checks := 0
var failures := PackedStringArray()
var made: Script
var surface_reads := 0

func _initialize() -> void:
	call_deferred("_run")

func check(is_valid: bool, issue: String) -> void:
	checks += 1
	if not is_valid:
		failures.append(issue)

func _run() -> void:
	check(ResourceLoader.exists(FX_PATH), "The energy-driven spray and wake stage must exist")
	if failures.is_empty():
		made = load(FX_PATH)
		check(made != null, "The V2 GDScript and its local shaders load")
	if made != null:
		quiet_and_pause()
		break_power_and_runoff()
		wake_distance_and_cleanup()
		partial_wet_rail()
		hard_budget_and_replay()
		surface_probe_budget()
		local_packet_budget()
	for issue in failures:
		printerr("FAIL: ", issue)
	print("V2 water FX: %d checks; %s" % [checks, "PASS" if failures.is_empty() else "FAIL"])
	quit(0 if failures.is_empty() else 1)

func flat(_x: float, _z: float) -> float:
	return 0.0

func current(_x: float, _z: float) -> Vector3:
	return Vector3(0.65, 0.0, 0.38)

func create_fx(flow: Callable = Callable()):
	var fx = made.new()
	root.add_child(fx)
	fx.configure_water(flat, flow if flow.is_valid() else current)
	return fx

func tick(fx, i: int, speed: float = 0.0, planing: float = 0.0, dt: float = STEP, continuity: int = 0) -> void:
	fx.step(dt, Vector3(i*speed*dt, .05, -20.0), Vector3(speed,0,0), planing, continuity)

func quiet_and_pause() -> void:
	var fx = create_fx()
	for i in 200:
		fx.emit_break(Vector3(0, .35, -20), Vector3.ZERO, -1.0)
		tick(fx, i, 9.0, 0.0)
	fx.emit_break(Vector3(NAN, 1, -20), Vector3.ZERO, 200000.0)
	fx.emit_break(Vector3(0, 1, -20), Vector3(INF, 0, 0), 200000.0)
	fx.emit_break(Vector3(0, 1, -20), Vector3.ZERO, INF)
	tick(fx, 201)
	var quiet: Dictionary = fx.inspect()
	check(quiet.spawned == PackedInt32Array([0,0,0,0]) and quiet.draw_instances == Vector2i.ZERO,
		"no eligible break or wet board creates zero particles even with significant visual movement")
	fx.emit_break(Vector3(2, 0.90, -20), current(2,-20), 95000.0)
	tick(fx, 202)
	var early: Dictionary = fx.inspect(true)
	check(early.live[CREST] > 0 and early.live[CREST] <= 3,
		"one exceptional break emits a few visible representatives, not an instant spray explosion")
	var born_clean := true
	for p in early.particles:
		born_clean = born_clean and p.alpha <= 0.012 and p.position.distance_to(Vector3(2,.9,-20)) < .20
	check(born_clean, "droplets fade in from their measured break position")
	fx.step(0.0,Vector3(800,100,-300),Vector3.ZERO,0.0,100)
	check(fx.inspect(true) == early, "zero-time update freezes even when camera or board data changes")
	for i in range(203, 258):
		tick(fx, i)
	var body: Dictionary = fx.inspect()
	check(body.spawned[CREST] == early.spawned[CREST], "quiet frames cannot leak queued new air emissions")
	check(body.spawned[WHITE] > 0, "falling spray makes a new surface fleck at actual water contact")
	for i in range(258, 380):
		tick(fx, i)
	check(fx.inspect().draw_instances == Vector2i.ZERO, "the impulse disappears completely after bounded lifetimes")
	fx.free()

func break_power_and_runoff() -> void:
	var low = create_fx()
	var high = create_fx()
	for i in 166:
		for fx in [low,high]:
			var joules := 42.0 if fx == low else 2100.0
			fx.emit_break(Vector3(.30,-.015,-21), current(.3,-21), joules)
			tick(fx, i)
	var small: Dictionary = low.inspect(true)
	var big: Dictionary = high.inspect(true)
	check(small.spawned[CREST] > 0 and big.spawned[CREST] > small.spawned[CREST]*4,
		"sustained dissipation modulates spray output rather than playing an authored cycle")
	var drifted := false
	var wet_locked := true
	for p in big.particles:
		if p.kind == WHITE:
			drifted = drifted or p.position.x>.62
			wet_locked = wet_locked and p.position.y >= 0.0 and p.position.y < .10
	check(big.live[WHITE]>0 and drifted and wet_locked, "surface foam advects under the measured current and follows the surface")
	check(big.peak_crest_tick <= 4, "large nearby events cannot produce a one-frame particle explosion")
	low.free()
	high.free()

func wake_distance_and_cleanup() -> void:
	var sixty = create_fx()
	var thirty = create_fx()
	var drifting = create_fx(func(_x: float,_z: float) -> Vector3: return Vector3.RIGHT*8)
	var parked = create_fx()
	for i in range(181):
		tick(sixty, i, 8.0, .91, STEP)
		if i<91:
			tick(thirty, i, 8.0, .91, 2.0*STEP)
		tick(drifting, i, 8, .91, STEP)
		parked.step(STEP,Vector3(0,.05,-20),Vector3.RIGHT*8,.91,0)
	var a: Dictionary = sixty.inspect()
	var b: Dictionary = thirty.inspect()
	check(a.spawned[WAKE]>25 and a.spawned[RAIL]>10, "a genuinely moving planing board lays both a wake and rail spray")
	check(absi(a.spawned[WAKE]-b.spawned[WAKE]) <= 2 and absi(a.spawned[RAIL]-b.spawned[RAIL]) <= 2,
		"the same walked path has the same density with 30Hz or 60Hz input")
	check(drifting.inspect().live[WAKE] == 0 and parked.inspect().live[WAKE] == 0,
		"no wake in still contact or when the board simply travels with the water")
	for i in range(181, 194):
		sixty.emit_break(Vector3(2,2,-23), current(2,-23), 4000.0)
		tick(sixty, i, 8.0, .91)
	var before: Dictionary = sixty.inspect()
	sixty.step(STEP, Vector3(90,.05,-27), Vector3.RIGHT*8,.91,1)
	var after: Dictionary = sixty.inspect()
	check(before.live[WAKE] > 0 and before.live[CREST] > 0 and after.live[CREST] > 0
		and after.live[WAKE] == 0 and after.live[RAIL] == 0, "recovering clears board effects, never persistent natural weather")
	for i in range(20):
		sixty.step(STEP,Vector3(90+i*.15,.05,-27),Vector3.RIGHT*9,.91,1)
	check(sixty.inspect().live[WAKE] > 0, "the next measured path can leave a new wake after recovery")
	sixty.step(STEP,Vector3(-420,.05,-27),Vector3.RIGHT*9,.91,1)
	check(sixty.inspect().live[WAKE] == 0 and sixty.inspect().live[RAIL] == 0,
		"a discontinuity not annotated by the caller still cannot draw a wake across the level")
	for fx in [sixty, thirty, drifting, parked]:
		fx.free()

func partial_wet_rail() -> void:
	var fx=made.new()
	fx.linea=true
	root.add_child(fx)
	fx.configure_water(flat,func(_x:float,_z:float)->Vector3:return Vector3.ZERO)
	var worst:=0.
	# Falling spray and a fast, partly wetted rail share the fixed pool.
	for i in 145:
		var at:=Vector3(i/30.*10.,.05,-20.)
		fx.step(1./30.,at,Vector3.RIGHT*10.,1. if i<100 else .18,0)
		if i<112: continue
		var gap:=INF
		for fleck in fx.inspect(true).particles:
			if fleck.kind==WAKE and fleck.alpha>.15:
				gap=minf(gap,at.distance_to(fleck.position))
		worst=maxf(worst,gap)
	check(worst<2.8,"the visible wake starts within one board length of the tail during partial planing")
	fx.free()

func hard_budget_and_replay() -> void:
	var a = create_fx()
	var b = create_fx()
	for i in 150:
		for fx in [a,b]:
			for x in 44:
				fx.emit_break(Vector3(x*.22-.5, 0.25 + float(x%2), -24.0),Vector3(.4,.1,.9),12000.0)
			tick(fx, i, 12.0, 1.0)
	var snap: Dictionary = a.inspect(true)
	check(snap == b.inspect(true), "identical measured fields and gestures yield identical lifetimes, positions and fades")
	check(snap.capacity <= 224 and snap.draw_instances.x + snap.draw_instances.y <= snap.capacity
		and snap.rejected_sources > 0, "even an adversarial event stream respects bounded world-space slots and queue size")
	check(snap.meshes == 2, "the complete effect uses two fixed instancing batches, no emitter Nodes per particle")
	a.free(); b.free()

func metered_height(_x: float, _z: float) -> float:
	surface_reads += 1
	return 0.0

func surface_probe_budget() -> void:
	var fx = create_fx()
	fx.configure_water(metered_height,current)
	var reads := 0
	var seen := 0
	for i in 245:
		for j in 17:
			fx.emit_break(Vector3(i*.15+j*.30-2.0,.38+float(j%2)*.7,-21.0),current(0,-21),1450.0)
		surface_reads = 0
		tick(fx,i,9.0,1.0)
		if i >= 145:
			reads += surface_reads
			var instances: Vector2i = fx.inspect().draw_instances
			seen += instances.x+instances.y
	print("FX busy surface reads/tick %.1f, instances/tick %.1f" % [reads/100.0,seen/100.0])
	check(reads/100.0 < 145.0 and seen/100.0 > 115.0,
		"a busy near-break scene limits physical height queries without deleting visible effects")
	fx.free()

func local_packet_budget() -> void:
	var fx = create_fx()
	tick(fx, 0)
	for i in range(1,45):
		for j in 35:
			fx.emit_break(Vector3(81+j,.75,-20),Vector3.RIGHT,95000.0)
		fx.emit_break(Vector3(2,.65,-20),Vector3.RIGHT,3800.0)
		tick(fx,i)
	var stats: Dictionary = fx.inspect(true)
	var local := true
	for p in stats.particles:
		local = local and p.position.x<8.0
	check(stats.live[CREST] > 4 and local,
		"distant, energetic crests cannot starve the nearby visible break's bounded packet queue")
	fx.free()
