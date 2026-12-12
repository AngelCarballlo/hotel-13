extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var r = game.run
	if not ("target_signal" in r):
		expect(false,"Visual signals need to distinguish current sight from earlier footstep and bell")
	else:
		r._load_floor(1)
		r.player=Vector2i(3,14)
		r.enemy=Vector2i(4,12)
		r.enemy_clock=3.0
		game._follow_floor()
		await tap(game._pad_point(Vector2i.UP))
		expect(r.player==Vector2i(3,13) and r.target_signal==Run.TargetSignal.NOISE and not r.visible_watch,"A close footstep on exposed tiles leaves a noise pulse")
		await tap(game._pad_point(Vector2i.UP))
		expect(r.player==Vector2i(3,12) and r.target_signal==Run.TargetSignal.SIGHT and r.visible_watch,"Sight replaces the noise pulse even when sound is the original clue")
		expect(r._lead=="sound","The original capture explanation does not change")
		await tap(game._pad_point(Vector2i.LEFT))
		expect(r.hiding() and not r.visible_watch and r.target_signal==Run.TargetSignal.SIGHT and r.heard_target==Vector2i(3,12),"In cover, the brief last-seen marker stays where you were, not at your live position")
		await frames(80)
		expect(r.target_signal==Run.TargetSignal.NONE and r.heard_target==Run.NONE,"No pursuit marker remains once its real signal expires")
		r._load_floor(1)
		r.player=Vector2i(4,14)
		r.enemy=Vector2i(6,7)
		r.enemy_clock=3.0
		game._follow_floor()
		await tile(Vector2i(4,13))
		expect(r.target_signal==Run.TargetSignal.LURE and r.heard_target==Vector2i(4,13),"Bell distraction stays centered at the bell regardless of audio setting")
	game.queue_free()
	await frames(3)
	print("Mute footstep, line of sight and lure through touch: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
