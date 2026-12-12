extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	game.run.enemy=Vector2i(9,4)
	game.run.player=Vector2i(10,5)
	if not game.has_method("tension_level"):
		expect(false,"Sneaking still has no localized heartbeat")
	else:
		expect(game.tension_level()==1 and not game.audio_ready,"An adjacent watched tile is a warning, with no audio before a user gesture")
		await tap(game._pad_point(Vector2i.LEFT))
		expect(game.audio_ready and game.tension_level()==2 and game.run.visible_watch,"A real thumb step into view accelerates the alarm")
		expect(game.heartbeat.stream is AudioStreamWAV and game.heartbeat.stream.data.size()>6000,"The heartbeat has a nonempty authored signal")
		var sample: AudioStreamWAV=game.heartbeat.stream
		var peaks: Array[int]=[0,0,0]
		for i in range(sample.data.size()/2):
			var region := 0 if i<sample.mix_rate*.085 else (1 if i<sample.mix_rate*.145 else 2)
			peaks[region]=maxi(peaks[region],absi(sample.data.decode_s16(i*2)))
		expect(peaks[0]>300 and peaks[2]>300 and peaks[1]<peaks[0]*.15,"Two quiet beats, not a notification beep")
		await tap(game._pad_point(Vector2i.RIGHT))
		expect(game.tension_level()==1 and not game.run.visible_watch,"Retreat returns to the gentle warning")
		await tap(Vector2(353,64))
		expect(game.quiet and not game.heartbeat.playing and game.heartbeat_wait==0,"Sound toggle silences danger immediately")
		await tap(Vector2(353,64))
		expect(not game.quiet,"The same visible sound button unmutes")
		game.notification(NOTIFICATION_APPLICATION_PAUSED)
		expect(not game.heartbeat.playing and game.heartbeat_wait==0,"Backgrounding stops the effect")
		game.notification(NOTIFICATION_APPLICATION_RESUMED)
		game.run.player=game.run.marker("H")
		expect(game.tension_level()==0,"The shelter stays silent even if near the enemy")
		game.run.player=game.run.marker("@")
		game.run.enemy=Vector2i(9,4)
		game.run._refresh_watch()
		expect(game.tension_level()==0,"You cannot hear directionless danger through distant walls")
		game.run.end_state="escaped"
		expect(game.tension_level()==0,"The sound is never active behind a verdict")
	game.queue_free()
	await frames(4)
	await create_timer(.11).timeout
	print("Localized Hotel heartbeat through touch: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
