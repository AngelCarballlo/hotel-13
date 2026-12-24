extends SceneTree
## Tap the actual practice menu. A restart may move the clock backwards, so
## inspect both wet and dry presentation history before taking another step.
const Sandbox := preload("res://prototype/surf_sandbox.tscn")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)

func tap(target: Button) -> void:
	check(target.is_visible_in_tree() and target.size.y >= 36., "Hidden action: " + target.name)
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 3
		event.pressed = pressed
		event.position = target.get_global_transform_with_canvas() * (target.size * .5)
		root.push_input(event, true)

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func run() -> void:
	var world := Sandbox.instantiate()
	var hud = world.pause_menu
	var config := "user://analytic-lineup-%d.cfg" % Time.get_ticks_usec()
	hud.preference_file = config
	root.add_child(world)
	world.set_physics_process(false)
	world.sound.set_muted(true)
	await process_frame
	await process_frame
	var rider = world.rider
	for dims in [Vector2(568, 320), Vector2(320, 568), Vector2(667,375), Vector2(390,844)]:
		hud.host.size = dims
		hud._place_controls(Vector2.ZERO)
		hud.set_paused(true)
		for page in ["Home","Guide","Settings","Waves"]:
			hud.show_settings(page == "Settings")
			if page == "Guide": hud.find_child("Guide", true, false).pressed.emit()
			if page == "Waves": hud.show_waves()
			for i in 4: await process_frame
			check(Rect2(Vector2.ZERO,dims).encloses(hud.panel.get_global_rect()),"Off-screen: " + page)
		hud.set_paused(false)
	hud._layout()
	await process_frame
	await process_frame
	var quick: Button = hud.find_child("QuickSurf", true, false)
	tap(quick)
	await process_frame
	await process_frame
	check(paused and hud.wave_picker.visible and not quick.visible, "Beach shortcut")
	tap(hud.find_child("giantIzquierda", true, false))
	check(not paused and rider.state == &"surf" and rider.heading.x < 0. and world.sim_time > 30., "Touch start")
	var origin: Vector3 = rider.position
	var epoch: float = world.sim_time
	world.step_simulation(1./30.)
	press(KEY_R)
	check(origin.is_equal_approx(rider.position) and world.sim_time == epoch, "Restart did not repeat the last wave")
	world.step_simulation(1./30.)
	press(KEY_ESCAPE)
	await process_frame
	await process_frame
	tap(hud.find_child("Repeat", true, false))
	check(not paused and origin.is_equal_approx(rider.position) and world.sim_time == epoch, "Touch repeat")
	press(KEY_T)
	check(paused and hud.wave_picker.visible, "Keyboard picker")
	press(KEY_ESCAPE)
	check(paused and hud.home.visible, "Back should stay paused")
	await process_frame
	tap(hud.find_child("Settings", true, false))
	await process_frame
	await process_frame
	check(paused and hud.settings.visible and hud.mute_button.has_focus(), "Settings focus")
	tap(hud.find_child("Light", true, false))
	tap(hud.find_child("Readout", true, false))
	tap(hud.find_child("Board", true, false))
	press(KEY_ESCAPE)
	press(KEY_ESCAPE)
	check(not paused, "Resume")
	world.step_simulation(1./30.)
	check(hud.readout.visible and "Tubo" in hud.readout.text, "Optional tube data")
	press(KEY_H)
	check(not hud.readout.visible and not hud.show_data, "Hide practice data")
	check(rider.board_profile == &"longboard" and world.surfer.get_node("Salitre").scale.z > 1., "Board length and handling")
	var sea: ShaderMaterial = world.sea.get_node("Sea").material_override
	check(sea.get_shader_parameter("light_style") == Vector2.RIGHT, "Preset did not reach water")
	var shortest := INF
	for hz: int in [30, 60]:
		for kind: StringName in [&"tube", &"giant"]:
			for side: int in [-1, 1]:
				world.start_wave(kind,side)
				check(rider.heading.x*side > .5 and rider.tube_amount > .25, "Shoulder or headroom")
				check(absf(world.sim_time-world._prev_time) < .001, "Clock streak across a restart")
				for mark: Vector4 in world.sea._trail:
					check(Vector2(mark.x,mark.y).distance_to(Vector2(rider.position.x,rider.position.z)) < .01, "Old wake")
				var inside := 0.
				for frame in 2*hz:
					world.step_simulation(1./hz)
					if rider.tube_amount < .12 or rider.state != &"surf": break
					inside += 1./hz
				shortest = minf(shortest,inside)
		world.start_wave(&"ramp",1)
		var launched := false
		for i in 4*hz:
			world.step_simulation(1./hz)
			launched = launched or rider.state == &"air"
		check(launched and rider.state == &"surf", "Ramp launch and landing")
		var mark: Vector4 = sea.get_shader_parameter("entry_mark")
		check(mark.z > 0. and mark.w > 0., "Missing impact")
		world.start_wave(&"tube",1)
		mark = sea.get_shader_parameter("entry_mark")
		check(mark.w == 0., "Stale landing foam")
	check(shortest >= 1.65, "No usable barrel after a start")
	world.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(config))
	print("analytic_lineup: shortest starting pocket %.2fs, menu, lighting, ramp and wet history" % shortest)
	quit(1 if failed else 0)
