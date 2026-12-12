extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var shelter: Vector2i = game.run.player+Vector2i.UP
	await tile(shelter)
	expect(game.run.hiding(),"The first shelter is reached by a single map step")
	await tap(game.ENTER)
	expect(game.run.event=="listen" and game.run.player==shelter and game.echo_for==0.0,"First listen spends a beat without movement or distant positional sound")
	if not ("listen_response" in game):
		expect(false,"The silent action has no confirmation")
	else:
		expect(game.listen_response>0.0,"A local acknowledgement confirms listening with sound muted")
		await frames(40)
		expect(game.listen_response==0.0 and game.echo_for==0.0,"Acknowledgement fades, never invents footsteps")
		await tap(game.ENTER)
		await tile(shelter+Vector2i.DOWN)
		expect(game.listen_response==0.0,"Stepping out clears the listening cue")
	game.queue_free()
	await frames(3)
	print("First shelter listening acknowledgement: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
