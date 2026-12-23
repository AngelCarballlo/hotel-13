extends SceneTree
## Opt-in vertical slice: actual touch events from sand, no teleporting to a crest.
func _initialize() -> void: run.call_deferred()

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1); return
	var analytic := "--analytic-sea" in OS.get_cmdline_user_args()
	var expected := "res://prototype/surf_sandbox.tscn" if analytic else "res://main.tscn"
	for frame in 8:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == expected: break
	var world = current_scene
	var other := "MarDeFondo" if analytic else "FreeSurfPrototype"
	if world == null or world.scene_file_path != expected or root.get_node_or_null(NodePath(other)) != null or root.get_node_or_null("Launch") != null:
		printerr("Expected exactly one sandbox: ", expected); quit(1); return
	if not analytic:
		print("Default sandbox only: ", world.scene_file_path); quit(0); return
	world.set_physics_process(false)
	world.sound.set_muted(true)
	var hz := Engine.physics_ticks_per_second
	var centre := root.get_visible_rect().size * .5
	var left := "left" in OS.get_cmdline_user_args()
	var press := InputEventScreenTouch.new()
	press.index = 1; press.position = centre; press.pressed = true
	root.push_input(press, true)
	var start: Vector3 = world.rider.position
	var dry: bool = start.y > world.field.sample_height(start.x,start.z,world.sim_time)
	var first := INF
	var riding := 0
	var worst_draft := 0.0
	for tick in 16*hz:
		var t := float(tick)/hz
		var target := Vector2.UP if t < 7.0 else Vector2(-.65 if left else .65,-.75)
		var drag := InputEventScreenDrag.new()
		drag.index = 1; drag.position = centre + target.normalized()*minf(140,centre.y*.8)
		root.push_input(drag, true)
		world.step_simulation(1./hz)
		if world.rider.state != &"surf": continue
		first = minf(first,t); riding += 1
		var p: Vector3 = world.rider.position
		worst_draft = maxf(worst_draft,world.field.sample_height(p.x,p.z,world.sim_time)-p.y)
	var x: float = world.rider.position.x-start.x
	var ok := dry and first < 9.0 and riding > 5*hz and worst_draft < .30 and x*(-1. if left else 1.)>4.
	print("Sandbox 3: dry=%s; first ride %.2fs; riding %.2fs; max draft %.3fm; alongshore %.1fm" % [dry,first,float(riding)/hz,worst_draft,x])
	world.queue_free(); await process_frame; await process_frame
	quit(0 if ok else 1)
