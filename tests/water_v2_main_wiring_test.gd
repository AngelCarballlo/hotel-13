extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game: Node3D = load("res://main.tscn").instantiate()
	root.add_child(game)
	if not game.has_method("get_water_v2"):
		printerr("gameplay still uses the legacy water path")
		game.queue_free()
		await process_frame
		quit(1)
		return
	await physics_frame
	await physics_frame
	await physics_frame
	var field: Object = game.get_water_v2()
	var result: bool = is_instance_valid(field) and field.epoch()>0 		and is_equal_approx(game.sim_time,field.time()) and game.rider._field==field 		and game.breaker==field.breaker and game.ocean.field_epoch() == field.epoch()
	print("V2 scene routes time, rider, breaker and rendered mesh through one epoch: ",result)
	game.queue_free()
	await process_frame
	quit(0 if result else 1)
