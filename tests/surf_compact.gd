extends SceneTree
# Confirm that lower-frequency web updates still form hollow breaking waves.
const Field := preload("res://water/v2/navigable_field.gd")
const Lip := preload("res://water/v2/breaker.gd")
var impacts := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var field := Field.new()
	var lip := Lip.new()
	root.add_child(lip)
	if not field.reset(true) or not field.coastal.start_swell():
		quit(1)
		return
	var start := field.epoch()
	var sea := field.coastal
	lip.configure(sea.face_at,sea.break_hint,-66,66,3.3)
	lip.set_surface_sampler(sea.surface_at)
	lip.set_bed_sampler(sea.Bed.height)
	lip.set_contact_medium(sea.REENTRY_DENSITY,0.012)
	lip.reentry.connect(sea.queue_reentry)
	lip.reentry.connect(func(_p,_v,_r,_j,_age): impacts += 1)
	field.breaker = lip
	var clearance := 0.0
	for frame in 900:
		if not field.advance(1.0/30) or field.epoch() != start+(frame+1)*3:
			printerr("Water tick failed at ",frame)
			quit(1)
			return
		for i in range(-12,13):
			var x := i*3.3
			if lip.breaker_strength(x)<0.2: continue
			var tip := lip.breaker_point(x,1.0)
			clearance = maxf(clearance,lip.tube_clearance(x,tip.z))
	print("Compact water: ",impacts," impacts, peak clearance ",clearance)
	lip.queue_free()
	quit(0 if impacts>0 and clearance>1.0 else 1)
