extends SceneTree
# Compact shipping simulation + a production touch route: ride the shoulder and
# release as the face runs out. No position, velocity, camera or water overrides.
# CI exercises the rig invariants; -- --compact adds the full gesture replay.
const World := preload("res://main.tscn")
const Visual := preload("res://presentation/surfer_visual.gd")

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--compact" in args:
		check_rig()
		return
	var w = World.instantiate()
	root.add_child(w)
	w.set_physics_process(false)
	w.sound.set_muted(true)
	var r = w.rider
	var skel: Skeleton3D = w.surfer.find_child("Skeleton3D", true, false)
	var hips := skel.find_bone("Hips")
	var centre := root.get_visible_rect().size*.50
	var folder := args[args.find("frames")+1] if "frames" in args else ""
	if not folder.is_empty(): DirAccess.make_dir_recursive_absolute(folder)
	var hz := Engine.physics_ticks_per_second
	var count := 0
	var min_hip := INF
	var first_submerged := -1.0
	var best_depth := 0.0
	var cover := 0
	var last := &"walk"
	var audit_shore := "shore" in args
	var wet_shore_frames := 0
	var deep_walk_frames := 0
	for tick in range(1,roundi((21.0 if audit_shore else 18.4)*hz)+1):
		var t:=float(tick)/hz
		if tick==1 or tick==roundi(14.20*hz):
			var touch := InputEventScreenTouch.new()
			touch.index = 0
			touch.position = centre
			touch.pressed = tick==1
			root.push_input(touch,true)
		if t<14.20:
			var dir := Vector2(-.18,-1) if t<(8.42 if hz==30 else 7.82) else Vector2(1,.1)
			if t>12.4: dir=Vector2(1,-.28)
			if t>13.25: dir=Vector2(1,.55)
			var drag := InputEventScreenDrag.new()
			drag.index = 0
			drag.position = centre+dir.normalized()*minf(180,centre.y*.9)
			root.push_input(drag,true)
		if not w.step_simulation(1.0/hz):
			printerr("Water refused a simulation step"); quit(1); return
		var depth: float = w.water_v2.sample_height(r.position.x,r.position.z,w.sim_time)-r.position.y
		var speed := Vector2(r.velocity.x,r.velocity.z).length()
		var hip := skel.get_bone_global_pose(hips).origin.y
		if "diag" in args and (last != r.state or t>17):
			print("%.2f %s depth %.3f speed %.3f planing %.2f bulk %.2f hips %.2f cover %.2f" % [t,r.state,depth,speed,r.physical_planing,r._bulk.depth_weight,hip,r.tube_amount])
		last = r.state
		if audit_shore and r.position.z>.25:
			var flood: float = w.water_v2.sample_height(r.position.x,r.position.z,w.sim_time)-w.coast.sample_ground(r.position.x,r.position.z)
			if flood>.65:
				wet_shore_frames+=1
				deep_walk_frames+=int(r.state==&"walk")
		if "trace" in args:
			print("PHYS ",tick," ",var_to_bytes([r.state,r.transform,r.velocity,r.physical_planing]).hex_encode())
		if r.state==&"surf" and r.tube_amount>.45: cover += 1
		if r.state==&"surf" and r.tube_amount<.15 and depth>.025 and r.physical_planing<.42 and speed<5.0 and t>14.2:
			if first_submerged<0: first_submerged=t
			count+=1
			min_hip=minf(min_hip,hip)
			best_depth=maxf(best_depth,depth)
		if not folder.is_empty() and t>=(17.5 if audit_shore else 16.65) and t<(20.2 if audit_shore else 18.40) and tick % 4 == 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/%04d.jpg" % [folder,tick],.90)
	print("Submerged surf frames=%d, first %.3fs, max depth %.3fm, min hip %.3fm; tube %d frames" % [count,first_submerged,best_depth,min_hip,cover])
	var ok := count>4 and cover>=hz and min_hip<.62
	if audit_shore:
		print("Flooded onshore frames %d; illegally grounded frames %d" % [wet_shore_frames,deep_walk_frames])
		ok=ok and wet_shore_frames>=6 and deep_walk_frames==0
	if not ok: printerr("Wet rail stance or flooded shore contract failed")
	w.free()
	quit(0 if ok else 1)

func check_rig() -> void:
	var surfer := Visual.new()
	root.add_child(surfer)
	var skel: Skeleton3D = surfer.find_child("Skeleton3D", true, false)
	var hips := skel.find_bone("Hips")
	var foot_l := skel.find_bone("FootL")
	var foot_r := skel.find_bone("FootR")
	var board := surfer.get_node("Salitre") as Node3D
	var normal := Vector3.UP
	var velocity := Vector3(3.9,0,0)
	for frame in 120:
		surfer.set_context(false,0.0,0.0,0.17,0.90)
		surfer.apply_pose(1.0/60.0,&"surf",velocity,0.0,normal,0.0)
	var planing := skel.get_bone_global_pose(hips).origin.y
	var support_l := skel.get_bone_global_pose(foot_l).origin
	var support_r := skel.get_bone_global_pose(foot_r).origin
	var exact_deck := board.transform
	for frame in 14:
		surfer.set_context(false,0.0,0.0,0.17,0.04)
		surfer.apply_pose(1.0/60.0,&"surf",velocity,0.0,normal,0.0)
	var braced := skel.get_bone_global_pose(hips).origin.y
	var anchored := board.transform.is_equal_approx(exact_deck) and skel.get_bone_global_pose(foot_l).origin.distance_to(support_l)<.002 and skel.get_bone_global_pose(foot_r).origin.distance_to(support_r)<.002
	for frame in 120:
		surfer.set_context(false,0.0,0.0,0.0,0.04)
		surfer.apply_pose(1.0/60.0,&"surf",velocity,0.0,normal,0.0)
	var recovered := skel.get_bone_global_pose(hips).origin.y
	# At non-planing walking/swimming the controller still owns support and
	# state; this stance cannot leave the board behind or shift its root.
	var ok := planing>.72 and braced<.50 and recovered>.72 and anchored
	print("Planing %.3fm, grounded crouch %.3fm, recovered %.3fm, planted soles %s" % [planing,braced,recovered,anchored])
	surfer.free()
	quit(0 if ok else 1)
