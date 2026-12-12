extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var r=game.run
	r.player=Vector2i(5,4)
	r.enemy=Vector2i(9,2)
	r.enemy_clock=2.0
	r.doors[Vector2i(6,2)]=true
	await tap(game._pad_point(Vector2i.UP))
	var normal:float=game.step_player.volume_db
	var step:=Vector2i(8,2)
	r.heard_target=step
	r.noise_time=1.5
	r.enemy_clock=.015
	await frames(3)
	expect(r.enemy==step and game.echo_for>0.0 and game.echo_cell==Vector2i(5,2),"The rustle stays routed around the bend and never reveals the guard")
	expect(game.step_player.volume_db<normal-4.0,"Overlapping player footsteps are lowered so the patrol cue is audible")
	r.enemy_clock=2.0
	await frames(16)
	expect(is_equal_approx(game.step_player.volume_db,normal),"Normal floor gain returns after the short cue")
	game.quiet=true
	r.enemy=Vector2i(9,2)
	await frames(2)
	r.heard_target=step
	r.noise_time=1.5
	r.enemy_clock=.015
	await frames(4)
	expect(is_equal_approx(game.step_player.volume_db,normal),"Visual cue in mute does not create an audio mix")
	game.queue_free()
	await frames(3)
	print("Patrol cue has space in the mix: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
