extends SceneTree
# godot --headless --path . -s res://tests/coast.gd
var failed := 0

func check(condition: bool, message: String) -> void:
	if not condition:
		failed += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	call_deferred("_test")

func _test() -> void:
	if not ResourceLoader.exists("res://coast/coast.gd") or not ResourceLoader.exists("res://coast/surf_audio.gd"):
		printerr("FAIL: playa y mezcla de mar no implementadas")
		quit(1)
		return
	var coast = load("res://coast/coast.gd").new()
	root.add_child(coast)
	for z in [-9.0, 0.0, 1.0, 7.0, 16.0, 28.0]:
		for x in [-28.0, 0.0, 25.0]:
			check(is_equal_approx(coast.sample_ground(x,z), z*(0.29 if z<0.0 else 0.07)), "playable shoreline must match visible mesh")
	check(coast.find_children("*","WorldEnvironment",true,false).size()==1,"sky exists")
	check(coast.find_children("*","DirectionalLight3D",true,false).size()==1,"sun exists")
	check(coast.find_children("*","MeshInstance3D",true,false).size()>=3,"sand, plant and rock meshes present")
	coast.apply_time(2.4)
	if not coast.has_method("track_rider"):
		printerr("FAIL: no huellas de arena ligadas a una pisada real")
		quit(1)
		return
	var prints=coast.get_node("Footprints").multimesh
	check(prints.visible_instance_count==0,"clear sand on spawn")
	coast.track_rider(Vector3(0,.35,5),Vector3.ZERO,&"walk")
	coast.track_rider(Vector3(0,.35,5),Vector3.ZERO,&"walk")
	check(prints.visible_instance_count==0,"idle walker leaves no marks")
	for i in 28:
		coast.track_rider(Vector3(float(i)*.08,.35,5),Vector3.RIGHT*3.,&"walk")
	var made:int=prints.visible_instance_count
	check(made>=2 and made<=5,"footfalls follow actual stride")
	for i in 15:
		coast.track_rider(Vector3(float(i)*.2,.35,-1),Vector3.RIGHT*4.,&"surf")
	check(prints.visible_instance_count==made,"no prints on water")
	coast.track_rider(Vector3(50.,.42,6),Vector3.ZERO,&"walk")
	check(prints.visible_instance_count==made,"no mark on teleport")

	var sound=load("res://coast/surf_audio.gd").new()
	root.add_child(sound)
	var layers=sound.find_children("*","AudioStreamPlayer",true,false)
	check(layers.size()>=4,"independent layers")
	for layer in layers:
		check(not layer.playing,"no autoplay before a gesture")
	sound.advance(0.1,&"surf",12.0,0.5)
	for layer in layers: check(not layer.playing,"movement must not unlock sound")
	sound.start()
	await create_timer(.14).timeout
	sound.start()
	sound.advance(0.5,&"surf",12.0,1.0)
	check(sound.get_node("Sea").playing,"gesture starts ocean bed")
	var rail=sound.get_node("Rail")
	var tube=sound.get_node("Tube")
	check(rail.volume_db>-40.0,"physical speed audible")
	check(tube.volume_db>-40.0,"cavern audible inside barrel")
	for i in 12: sound.advance(0.25,&"walk",0.0,0.0)
	check(rail.volume_db< -46.0 and tube.volume_db< -46.0,"rail and tube clear ashore")
	sound.advance(0.1,&"wipeout",7.5,0.0)
	await create_timer(.14).timeout
	check(sound.get_node("Entry").playing,"water entry on wipeout")
	sound.set_muted(true)
	check(sound.get_node("Sea").stream_paused and not sound.get_node("Entry").playing,"mute silences both loop and event")
	sound.set_muted(false)
	check(not sound.get_node("Sea").stream_paused,"unmute resumes only after gesture")
	await create_timer(.14).timeout
	for layer in layers: layer.stop()
	coast.queue_free()
	sound.queue_free()
	await process_frame
	await create_timer(.14).timeout
	print("coast/audio contract: ", "PASS" if failed==0 else "FAIL")
	quit(0 if failed==0 else 1)
