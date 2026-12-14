extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var r=game.run
	r.player=Vector2i(5,4)
	r.enemy=Vector2i(9,2)
	r.enemy_clock=2.0
	if not (r.has_method("player_sees_watcher") and r.has_method("watcher_echo") and "echo_for" in game):
		expect(false,"The watcher is still seen through walls and has no spatial footsteps")
	else:
		var step:=Vector2i(8,2)
		expect(not r.player_sees_watcher() and r.watcher_echo(step)==Run.NONE,"Walls and closed service door block useful sight and sound")
		r.doors[Vector2i(6,2)]=true
		await tap(game._pad_point(Vector2i.UP))
		expect(r.player==Vector2i(5,3) and not r.player_sees_watcher(),"A physical thumb step reaches the bend without revealing the ghost")
		expect(r.watcher_echo(step)==Vector2i(5,2),"The open hall carries the sound around the corner, not through the wall")
		r.heard_target=step
		r.noise_time=1.5
		r.enemy_clock=.015
		await frames(6)
		expect(r.enemy==step and game.echo_for>0.0 and game.echo_cell==Vector2i(5,2),"A real patrol footstep gives a cue even in mute mode")
		await tap(game._pad_point(Vector2i.RIGHT))
		expect(r.player==Vector2i(5,3) and game.echo_for>0.0 and game.echo_cell==Vector2i(5,2),"A blocked turn cannot erase the live footstep cue")
		game.notification(NOTIFICATION_APPLICATION_PAUSED)
		var left: float=game.echo_for
		await frames(20)
		expect(is_equal_approx(game.echo_for,left),"Locking the phone freezes the clue with the patrol")
		game.notification(NOTIFICATION_APPLICATION_RESUMED)
		r.enemy_clock=2.
		await frames(40)
		expect(game.echo_for==0.0,"The direction cue fades rather than becoming an enemy tracker")
		r.enemy=Vector2i(9,2)
		await frames(2)
		r.heard_target=step
		r.noise_time=1.5
		r.enemy_clock=.015
		await frames(6)
		expect(game.echo_for>0.0,"A second patrol footstep gives a fresh cue")
		r.enemy_clock=2.
		await tap(game._pad_point(Vector2i.DOWN))
		expect(r.player==Vector2i(5,4) and game.echo_for==0.0,"Moving away clears the old directional cue")
		await tap(game._pad_point(Vector2i.UP))
		r.enemy=Vector2i(4,3)
		expect(r.player_sees_watcher(),"A nearby guard in open sight is still drawn")
		if not game.has_method("_step_sound"):
			expect(false,"A hidden footstep has no sound even when unmuted")
		else:
			var wav: AudioStreamWAV=game._step_sound()
			var peak:=0
			for i in range(0,wav.data.size(),2):
				peak=maxi(peak,absi(wav.data.decode_s16(i)))
			expect(wav.get_length()<.2 and peak>800 and peak<.35*32768,"Occluded footstep is short, muffled, and leaves room for warnings")

	game.queue_free()
	await frames(3)
	print("Watcher sounds through real scene: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
