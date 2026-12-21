extends SceneTree
## A delayed draw may consume two fixed ticks; only the last committed sea is presented.
const World := preload("res://main.tscn")
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var w=World.instantiate()
	root.add_child(w)
	w.set_physics_process(false)
	var dt:=1.0/Engine.physics_ticks_per_second
	var drawn:int=w.ocean.field_epoch()
	var board_start:Vector3=w.rider.position
	if not w.step_simulation(dt,true) or not w.step_simulation(dt,true): return fail("rejected fixed tick")
	if w.water_v2.epoch()<=drawn or w.ocean.field_epoch()!=drawn or not w.breaker._mesh_pending:
		return fail("intermediate tick presented or hidden from the solver")
	w._process(0.0)
	if w.breaker._mesh_pending or w.ocean.field_epoch()!=w.water_v2.epoch(): return fail("mixed draw epochs")
	for x in [-65.0,66.0]:
		var sample:Vector4=w.water_v2.coastal.face_at(x,-30.0)
		if sample.z<=0.0 or w.breaker.breaker_strength(x)!=0.0 or w.water_v2.fluid_segments(Vector3(x,sample.x-.1,-30.0),w.sim_time).is_empty():
			return fail("open sea or bulk contact disappeared outside the curl")
	if not w.rider.position.is_finite() or w.rider.position.distance_to(board_start)>1.0: return fail("stationary board jumped")
	if not w.step_simulation(dt) or w.ocean.field_epoch()!=w.water_v2.epoch(): return fail("immediate replay no longer syncs")
	print("PASS two committed ticks → one displayed ocean/sheet, outer sea navigable, immediate replay unchanged")
	quit(0)

func fail(why:String) -> void:
	printerr("FAIL "+why)
	quit(1)
