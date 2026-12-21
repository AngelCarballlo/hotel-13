extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game.sound.set_muted(true)
	await process_frame
	var tap := InputEventScreenTouch.new()
	tap.position = game.quick_surf.get_global_rect().get_center()
	tap.pressed = true
	root.push_input(tap,true)
	tap.pressed = false
	root.push_input(tap,true)
	var start: Vector3 = game.rider.position
	var surf_frames := 0
	var peak_speed := 0.0
	for tick in 90:
		if not game.step_simulation(1.0/30.0):
			break
		if game.rider.state == &"surf":
			surf_frames += 1
		peak_speed = maxf(peak_speed,game.rider.velocity.length())
	var passed: bool = surf_frames >= 75 and game.rider.position.x > start.x+7.0 and not game.quick_surf.visible
	print("Quick entry surf frames ",surf_frames," position ",game.rider.position," speed ",peak_speed," final ",game.rider.state)
	game.queue_free()
	await process_frame
	quit(0 if passed else 1)
