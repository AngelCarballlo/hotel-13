extends SceneTree
## Measure only step_simulation on a reproducible 24-second route. Excludes
## scene creation, input dispatch, drawing, shader compilation and audio.
const Scene := preload("res://prototype/surf_sandbox.tscn")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var totals: Array[int] = []
	for n in 6:
		var world = Scene.instantiate()
		world.pause_menu.preference_file = "user://travesia-%d.cfg" % Time.get_ticks_usec()
		root.add_child(world)
		world.set_physics_process(false)
		world.sound.set_muted(true)
		await process_frame
		var hz := Engine.physics_ticks_per_second
		var screen := Vector2(1280,720)
		var start := screen * .5
		world.rider.begin_pointer(1,start,screen)
		var toward := Vector2.UP
		var elapsed := 0
		var barrel := 0
		var surfing := 0
		for i in 24 * hz:
			if world.rider.state == &"swim": toward = Vector2(.65,-.75).normalized()
			world.rider.drag_pointer(1, start + toward * 140.)
			var before := Time.get_ticks_usec()
			world.step_simulation(1./hz)
			elapsed += Time.get_ticks_usec() - before
			if world.rider.state == &"surf":
				surfing += 1
				if world.rider.tube_amount > .12: barrel += 1
		print("run %d   %d Hz   %.2f ms   %d surf   %d tube" % [n,hz,elapsed*.001,surfing,barrel])
		world.free()
		if surfing < 5 * hz or barrel < hz:
			push_error("Route skipped the barrel")
			quit(1)
			return
		if n > 0: totals.append(elapsed)
	totals.sort()
	print("Median CPU 24s = %.3f ms" % (totals[2]*.001))
	quit()
