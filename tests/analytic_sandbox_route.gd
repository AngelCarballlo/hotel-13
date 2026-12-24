extends SceneTree
## Public sandbox: actual touch events from sand, no teleporting to a crest.
func _initialize() -> void: run.call_deferred()

func run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1); return
	var analytic := not "--legacy-sea" in OS.get_cmdline_user_args()
	var expected := "res://prototype/surf_sandbox.tscn" if analytic else "res://main.tscn"
	for frame in 8:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == expected: break
	var world = current_scene
	var other := "MarDeFondo" if analytic else "FreeSurfPrototype"
	if world == null or world.scene_file_path != expected or root.get_node_or_null(NodePath(other)) != null or root.get_node_or_null("Launch") != null:
		printerr("Expected exactly one sandbox: ", expected); quit(1); return
	if not analytic:
		print("Legacy sandbox only: ", world.scene_file_path); quit(0); return
	world.set_physics_process(false)
	# Fast-forward in physics space, not against the last interpolated render camera.
	await physics_frame
	world.sound.set_muted(true)
	var hz := Engine.physics_ticks_per_second
	var centre := root.get_visible_rect().size * .5
	var left := "left" in OS.get_cmdline_user_args()
	var press := InputEventScreenTouch.new()
	press.index = 1; press.position = centre; press.pressed = true
	root.push_input(press, true)
	var start: Vector3 = world.rider.position
	var dry: bool = start.y > world.field.sample_height(start.x,start.z,world.sim_time)
	var follow_pocket := "pocket" in OS.get_cmdline_user_args()
	var clear_streak := 0.
	var longest_clear := 0.
	var commit_turn := false
	var streak := 0.0
	var longest := 0.0
	var first := INF
	var riding := 0
	var worst_draft := 0.0
	var worst_pan:=0.
	var worst_boom:=0.
	var last_boom:Vector3=world.chase.position-start
	var last_forward:Vector3=-world.chase.global_basis.z
	for tick in (24 if follow_pocket else 16)*hz:
		var t := float(tick)/hz
		commit_turn = commit_turn or (world.rider.state == &"swim" if follow_pocket else t >= 7.0)
		var target := Vector2(-.65 if left else .65,-.75) if commit_turn else Vector2.UP
		var drag := InputEventScreenDrag.new()
		drag.index = 1; drag.position = centre + target.normalized()*minf(140,centre.y*.8)
		root.push_input(drag, true)
		world.step_simulation(1./hz)
		var boom:Vector3=world.chase.position-world.rider.position
		var forward:Vector3=-world.chase.global_basis.z
		if tick>=hz:
			worst_boom=maxf(worst_boom,boom.distance_to(last_boom))
			worst_pan=maxf(worst_pan,last_forward.angle_to(forward)*hz)
		last_boom=boom;last_forward=forward
		if world.rider.state != &"surf":
			streak = 0.0; clear_streak=0.
			continue
		first = minf(first,t); riding += 1
		var p: Vector3 = world.rider.position
		if follow_pocket:
			streak = streak + 1./hz if world.field.tube_amount(p+Vector3.UP*.8,world.sim_time) > .04 else 0.
			longest = maxf(longest,streak)
			var clear:bool = streak>0. and not world.pause_menu.first_ride.visible
			var torso:Vector3=world.surfer.camera_anchor_world()
			var bounds:=root.get_visible_rect().grow(-2.)
			for anchor:Vector3 in [p,torso+Vector3.UP*.50]:
				clear=clear and not world.chase.is_position_behind(anchor) and bounds.has_point(world.chase.unproject_position(anchor))
			if clear:
				for i in range(1,20):
					var ray:Vector3=torso.lerp(world.chase.global_position,i/20.)
					if ray.y<world.field.sample_height(ray.x,ray.z,world.sim_time)-.05 or world.field.shell_contact(ray,world.sim_time,.045):
						clear=false;break
			clear_streak=clear_streak+1./hz if clear else 0.
			longest_clear=maxf(longest_clear,clear_streak)
		worst_draft = maxf(worst_draft,world.field.sample_height(p.x,p.z,world.sim_time)-p.y)
	var x: float = world.rider.position.x-start.x
	var ok := dry and first < 9.0 and riding > 5*hz and worst_draft < .30 and x*(-1. if left else 1.)>4.
	print("Sandbox 3: dry=%s; first ride %.2fs; riding %.2fs; max draft %.3fm; alongshore %.1fm" % [dry,first,float(riding)/hz,worst_draft,x])
	if follow_pocket:
		print("Under the actual roof continuously: %.2fs" % longest)
		print("Unobstructed rider in barrel: %.2fs" % longest_clear)
		ok = ok and longest >= 4.0 and longest_clear >= 4.0 and worst_boom<2.9 and worst_pan<5.0
	world.queue_free(); await process_frame; await process_frame
	quit(0 if ok else 1)
