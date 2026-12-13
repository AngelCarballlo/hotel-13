extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	root.add_child(game)
	await frames(3)
	var r=game.run
	var arrival:=await travel(Vector2i(2,10),false) and await travel(Vector2i(3,10),false) and await reach("K") and await travel(Vector2i(5,15),false) and await reach("D")
	expect(arrival and r.level==1 and game.audio_ready and game.score.cue=="midnight","Fresh compact touch reaches the real lobby and enables its score")
	if not arrival:
		game.queue_free()
		await frames(2)
		quit(failures)
		return

	# Controlled chase snapshot. The headless driver skips automatic playback,
	# so prime the real tracked Ogg via the mixer channel at a nonzero phase.
	r.player=Vector2i(5,6)
	r.enemy=Vector2i(5,4)
	r.enemy_clock=4.0
	r.started=true
	await frames(3)
	expect(r.visible_watch,"A live pursuit is in progress before suspension")
	var score=game.score
	var bed: AudioStreamPlayer=score.channel["midnight"]
	bed.stream=load("res://art/score/midnight.ogg")
	bed.play(3.75)
	await create_timer(.12).timeout
	var actual:=bed.get_playback_position()
	expect(bed.playing and actual>3.5,"The real audio player has advanced to a nonzero phase")
	var patrol_clock: float=r.enemy_clock
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await create_timer(.08).timeout
	expect(not bed.playing and not score.enabled and r.enemy_clock==patrol_clock,"Pause silences the primary player and freezes the chase")
	expect(absf(score.resume_at-actual)<.15,"Pause remembers the last audible moment instead of the previous cue transition")
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await frames(3)
	expect(not score.enabled and r.enemy_clock==patrol_clock,"Foreground API without focus does not restart the music or chase")
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await frames(3)
	expect(score.enabled and score.cue=="midnight" and absf(score.resume_at-actual)<.15 and r.enemy_clock<patrol_clock,"Full focus restores the same bed and saved phase with the live chase")
	expect(game.chime.stream==null or not game.chime.playing,"Resuming the bed does not replay a momentary effect")

	game.queue_free()
	await frames(3)
	print("Escape score resumes its active phase: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
