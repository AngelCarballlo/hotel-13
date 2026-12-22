extends SceneTree
# Run after the one-time asset import: godot --headless --path . -s tests/camera_contract.gd
var failures := PackedStringArray()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var a = load("res://presentation/chase_camera.gd")
	var b = load("res://presentation/surfer_visual.gd")
	check(a != null, "The chase camera can be instanced")
	check(b != null, "The surf presentation can be instanced")
	if a and b:
		var root3 := Node3D.new()
		root.add_child(root3)
		var cam = a.new()
		var surfer = b.new()
		root3.add_child(cam)
		root3.add_child(surfer)
		cam.reset_chase(Vector3.ZERO, Vector3.FORWARD, &"walk")
		check(cam.position.z > 4.0 and cam.position.y > 1.0, "walk starts behind and above with room to read the approach")
		var swim_shot: Array = cam._composition(Vector3.ZERO,Vector3.FORWARD,Vector3.ZERO,&"swim",0.0)
		check(swim_shot[0].z > 3.70, "paddling frame shows the upcoming water without widening the lens")
		var fov_walk: float = cam.fov
		for i in 150:
			cam.set_wave_context(0.0,Vector3(0.6,0.8,0))
			cam.advance(1.0/60,Vector3(12,1,1),Vector3(0,0,-12),&"surf",Vector3.FORWARD)
		var open_pos: Vector3 = cam.position
		check(open_pos.z - 1.0 > 5.55, "open surf keeps a roomier solid boom, not just a wide-angle lens")
		check(cam.fov > fov_walk + 2.0, "fast surfing opens the lens")
		check(abs(cam.basis.x.y) < 0.0002, "horizon does not bank with the wave")
		for i in 160:
			cam.set_wave_context(1.0,Vector3(0.6,0.8,0))
			cam.advance(1.0/60,Vector3(12,1,1),Vector3(0,0,-12),&"surf",Vector3.FORWARD)
		check(cam.position.distance_to(Vector3(12,1,1)) < open_pos.distance_to(Vector3(12,1,1)) - 0.7,"tube camera moves nearer without a cut")
		var old_dir: Vector3 = -cam.basis.z
		cam.advance(1.0/60,Vector3(12,1,1),Vector3(0,0,12),&"surf",Vector3.BACK)
		check(old_dir.angle_to(-cam.basis.z) < deg_to_rad(8), "a reversal cannot whip the camera")
		cam.reset_chase(Vector3(400,0,1),Vector3.RIGHT,&"walk")
		check(cam.position.distance_to(Vector3(400,0,1)) < 7, "respawn reset cannot slew across the world")
		cam.reset_chase(Vector3.ZERO,Vector3.FORWARD,&"surf")
		var pos := Vector3.ZERO
		for i in 200:
			pos.z-=10.0/60
			cam.set_wave_context(1,Vector3.UP)
			cam.advance(1.0/60,pos,Vector3.FORWARD*10,&"surf",Vector3.FORWARD)
		check(cam.position.distance_to(pos)<3.75,"a continuously moving tube rider does not outpace the close camera")
		var skel: Skeleton3D = surfer.find_child("Skeleton3D",true,false)
		check(skel != null and skel.get_bone_count() >= 18, "original character has a deforming humanoid rig")
		if skel:
			var hip := skel.find_bone("Hips")
			var foot := skel.find_bone("FootL")
			var hand := skel.find_bone("HandR")
			for i in 100:
				surfer.set_context(false,0.0,0.0)
				surfer.apply_pose(1.0/60,&"surf",Vector3(0,0,-6),0.0,Vector3.UP,0.0)
			var arm0 := skel.get_bone_global_pose(skel.find_bone("UpperArmR")).origin
			var elbow := skel.get_bone_global_pose(skel.find_bone("ForeArmR")).origin
			var palm := skel.get_bone_global_pose(skel.find_bone("HandR")).origin
			check((arm0-elbow).angle_to(palm-elbow)<deg_to_rad(154),"trailing arm has a relaxed elbow rather than a locked balancing T")
			var hips_before := skel.get_bone_global_pose(hip).origin
			var foot_before := skel.get_bone_global_pose(foot).origin
			for i in 60:
				surfer.apply_pose(1.0/60,&"surf",Vector3(0,0,-6),1.0,Vector3.UP,0.0)
			var hips_after := skel.get_bone_global_pose(hip).origin
			var foot_after := skel.get_bone_global_pose(foot).origin
			check(hips_before.y-hips_after.y > 0.15,"jump charge visibly compresses the pelvis")
			check(foot_before.distance_to(foot_after) < 0.045,"charged feet stay planted on the deck")
			for i in 70:
				surfer.apply_pose(1.0/60,&"air",Vector3(0,1,-7),0.0,Vector3.UP,.1)
			var deck: Node3D = surfer.get_node("Salitre")
			check(skel.get_bone_global_pose(foot).origin.distance_to(deck.transform*Vector3(-.027,.112,-.370))<.035,"aerial does not levitate the front foot off the board")
			surfer.rotation.z=deg_to_rad(52)
			for i in 60:
				surfer.set_context(false,0,0)
				surfer.apply_pose(1.0/60,&"surf",Vector3(0,0,-6),0,surfer.global_basis.y,0)
			var delta_head := skel.get_bone_global_pose(skel.find_bone("Head")).origin-skel.get_bone_global_pose(hip).origin
			check((surfer.global_basis*delta_head).angle_to(Vector3.UP)<deg_to_rad(30),"upper body counterbalances a 52-degree rail instead of folding into the tube")
			surfer.rotation=Vector3.ZERO
			surfer.set_context(true,0,0)
			for i in 75:
				surfer.apply_pose(1.0/60,&"swim",Vector3(0,0,-2),0,Vector3.UP,0)
			var paddle_pose := skel.get_bone_global_pose(hand).origin
			for i in 18:
				surfer.apply_pose(1.0/60,&"swim",Vector3(0,0,-2),0,Vector3.UP,0)
			check(paddle_pose.distance_to(skel.get_bone_global_pose(hand).origin) > 0.10, "paddling arms stroke, not a held plank")
			check(skel.get_bone_global_pose(hip).origin.y < 0.34,"paddling uses a prone silhouette")
		root3.free()
	for f in failures:
		printerr("FAIL: ",f)
	if failures.is_empty():
		print("Surfer / camera integration contract passed.")
	quit(0 if failures.is_empty() else 1)
