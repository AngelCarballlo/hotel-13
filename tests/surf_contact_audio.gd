extends SceneTree
# Contact audio must be driven by the physics signal, not by riding/swimming.
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok:bool, message:String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _run() -> void:
	var sound = load("res://coast/surf_audio.gd").new()
	root.add_child(sound)
	if not sound.has_method("board_entry") or not sound.has_method("break_reentry"):
		printerr("FAIL: confirmed board and wave reentries cannot be heard")
		sound.free(); quit(1);return
	var board:AudioStreamPlayer = sound.get_node("BoardContact")
	var dunk:AudioStreamPlayer = sound.get_node("Entry")
	var point := Vector3(3,0,-12)
	var dt := 1.0/30.0
	sound.set_motion_context(point)
	sound.board_entry(point,Vector3.DOWN*4,260.,.7)
	sound.start()
	sound.advance(dt,&"surf",8.,0.)
	check(not board.playing,"locked contact does not replay on the first gesture")
	sound.advance(dt,&"air",8.,0.)
	sound.advance(dt,&"surf",8.,0.)
	check(not board.playing,"state alone must not invent a splash")
	sound.board_entry(point,Vector3.DOWN,65.,.14)
	sound.advance(dt,&"surf",3.,0.)
	check(board.playing and not dunk.playing,"clean landing has a distinct sound")
	var light_db:=board.volume_db
	board.stop()
	sound.board_entry(point,Vector3.DOWN*4,260.,.7)
	sound.advance(dt,&"surf",7.,0.)
	check(board.playing and board.volume_db > light_db+3.0,"impact energy is audible")
	board.stop()
	sound.advance(dt,&"surf",7.,0.)
	check(not board.playing,"same contact does not restart next tick")
	sound.board_entry(point,Vector3.DOWN*8,650.,.8)
	sound.advance(dt,&"wipeout",7.,0.)
	check(dunk.playing and not board.playing,"failed landing does not stack a board hit and body dunk")

	for i in 240:
		sound.advance(dt,&"swim",1.,0.)
	var wash:AudioStreamPlayer = sound.get_node("Shore")
	var dry_db:=wash.volume_db
	for i in 60:
		sound.break_reentry(point+Vector3.RIGHT*100,Vector3.DOWN*6,1.,175.,.4)
		sound.advance(dt,&"swim",1.,0.)
	check(absf(wash.volume_db-dry_db)<.15,"distant lip is not as loud as a close break")
	for i in 60:
		for j in 128:
			sound.break_reentry(point,Vector3.DOWN*6,1.,175.,.4)
		sound.advance(dt,&"swim",1.,0.)
	check(wash.volume_db>dry_db+2.5 and wash.volume_db<=-2.0,"nearby break drives a bounded wash, not an overlapping sound per vertex")
	for i in 240:
		sound.advance(dt,&"swim",1.,0.)
	check(absf(wash.volume_db-dry_db)<.15,"breaking wash subsides")
	sound.set_muted(true)
	sound.board_entry(point,Vector3.DOWN*4,260.,.7)
	sound.advance(dt,&"wipeout",2.,0.)
	sound.set_muted(false)
	sound.advance(dt,&"wipeout",2.,0.)
	check(not board.playing and not dunk.playing,"muted impact is never replayed")
	for player in sound.find_children("*","AudioStreamPlayer",true,false): player.stop()
	await create_timer(.14).timeout
	sound.queue_free()
	await process_frame
	await create_timer(.14).timeout
	print("Surf contact audio: ", "PASS" if failures==0 else "FAIL")
	quit(0 if failures==0 else 1)
