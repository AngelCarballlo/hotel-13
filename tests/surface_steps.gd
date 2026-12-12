extends "res://tests/campaign_touch.gd"

func peak(wav: AudioStreamWAV) -> int:
	var pcm := wav.data
	var result := 0
	for i in range(0,pcm.size(),2):
		result = maxi(result,absi(pcm.decode_s16(i)))
	return result

func exercise() -> void:
	root.size=Vector2i(320,568) if OS.get_cmdline_user_args().has("small") else Vector2i(390,844)
	game=APP.instantiate()
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	game.run.has_ledger=true
	game.run.end_state="escaped"
	await tap(Vector2(195,435))
	if not "step_player" in game:
		expect(false,"Successful moves have no surface foley")
	else:
		var r = game.run
		# Same nearby guard, different routes; this is a fixture, not a bypass of touch.
		r.player=Vector2i(3,11)
		r.enemy=Vector2i(7,10)
		r.enemy_clock=2.0
		await tap(game._pad_point(Vector2i.UP))
		var carpet: AudioStreamWAV=game.step_player.stream
		expect(r.player==Vector2i(3,10) and r.heard_target==Run.NONE and carpet!=null,"The long route is quiet to the guard but gives tactile feedback")
		r.player=Vector2i(6,11)
		r.enemy_clock=2.0
		await tap(game._pad_point(Vector2i.UP))
		var tile_sound: AudioStreamWAV=game.step_player.stream
		expect(r.player==Vector2i(6,10) and r.heard_target==r.player and tile_sound!=null,"The short route is audible to the guard and makes a separate step")
		if tile_sound and carpet:
			expect(carpet.data!=tile_sound.data and peak(carpet)<peak(tile_sound)*.6,"Carpet sounds dry and quieter than the floor")
			for clip: AudioStreamWAV in [carpet,tile_sound]:
				expect(clip.get_length()<.17 and clip.data.decode_s16(0)==0 and clip.data.decode_s16(clip.data.size()-2)==0,"Original step has a short, clean envelope")
		r.player=Vector2i(3,10)
		await tap(game._pad_point(Vector2i.LEFT))
		expect(r.player==Vector2i(3,10) and game.step_player.stream==tile_sound,"A blocked press never makes a step")
		await tap(Vector2(352,62))
		r.player=Vector2i(3,11)
		await tap(game._pad_point(Vector2i.UP))
		expect(game.quiet and game.step_player.stream==tile_sound,"Mute doesn't schedule a new clip")
		await tap(Vector2(352,62))
		game.notification(NOTIFICATION_APPLICATION_PAUSED)
		await tap(game._pad_point(Vector2i.UP))
		expect(r.player==Vector2i(3,10) and game.step_player.stream==tile_sound,"Background input cannot move or trigger footsteps")
		game.notification(NOTIFICATION_APPLICATION_RESUMED)
	game.queue_free()
	await frames(3)
	print("Wing surface steps: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
