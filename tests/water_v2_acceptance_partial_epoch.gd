extends SceneTree
# Expected error is intentionally induced at the second 1/120 s sub-step of
# a true 1/60 s main.tscn physics update. No production modification required.
const MAIN := preload("res://main.tscn")
const Hydro := preload("res://water/v2/hydro_core.gd")


class SecondStepFault extends "res://water/v2/hydro_core.gd":
	func prepare_step(eta: float = NAN, u: float = 0.0) -> bool:
		if _tick == 1:
			return false
		return super.prepare_step(eta, u)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := MAIN.instantiate()
	root.add_child(world)
	var field: Object = world.get_water_v2()
	var strips: Array[Hydro] = field.coastal.get("_strips")
	var original: Object = strips[-1]
	var fault := SecondStepFault.new()
	if not fault.setup(original.get("_bed"), original.get("_z0"), original.get("_dz"), original.get("_dt")):
		printerr("TEST SETUP: could not initialize last strip")
		quit(2)
		return
	strips[-1] = fault
	var mesh: MeshInstance3D = world.ocean
	var sea := mesh.get_active_material(0) as ShaderMaterial
	var before := [world.sim_time, field.time(), field.epoch(), mesh.field_epoch()]
	var accepted: bool = world.step_simulation(1.0 / 60.0)
	var snapshot := [world.sim_time, field.time(), field.epoch(), mesh.field_epoch(), world.breaker.get("_time"),
		float(sea.get_shader_parameter("ocean_time")), world.is_physics_processing(), strips[0].get("_tick"), fault.get("_tick")]
	var phase := float(snapshot[1])
	var coherent: bool = not accepted and not snapshot[6] and snapshot[2] == 1 and snapshot[7] == 1 and snapshot[8] == 1 \
		and snapshot[3] == snapshot[2] and is_equal_approx(snapshot[0],phase) \
		and is_equal_approx(snapshot[4],phase) and is_equal_approx(snapshot[5],phase)
	print("%s partial tick: %s -> %s [sim,field,cpu epoch,draw epoch,breaker,material,physics active,first strip,last strip]"
		% ["PASS" if coherent else "FAIL",before,snapshot])
	world.queue_free()
	await process_frame
	quit(0 if coherent else 1)
