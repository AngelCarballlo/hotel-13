extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var r=game.run
	r.enemy=Vector2i(9,4)
	r.player=Vector2i(4,5)
	if r.action_at(Vector2i(4,4))!="listen":
		expect(false,"The linen recess still has no deliberate listening action")
	else:
		expect(not r.interact(r.player),"No listening move while exposed")
		await tap(game._pad_point(Vector2i.UP))
		expect(r.hiding() and r.nearby()==r.player,"A real thumb step into cover enables the nearby listening action")
		var hid: Vector2i=r.player
		r.enemy=Vector2i(9,4)
		r.heard_target=Vector2i(11,4)
		r.noise_time=1.2
		r.enemy_clock=.44
		await tap(game.ENTER)
		expect(r.player==hid and r.enemy==Vector2i(10,4) and r.event=="listen","Listening advances exactly one footstep cue without moving the player")
		game.notification(NOTIFICATION_APPLICATION_PAUSED)
		var frozen: Vector2i=r.enemy
		await tap(game.ENTER)
		expect(r.enemy==frozen,"A backgrounded device can't take an extra listening step")
		game.notification(NOTIFICATION_APPLICATION_RESUMED)
		await tap(game._pad_point(Vector2i.DOWN))
		expect(not r.hiding() and r.action_at(r.player)!="listen","Leaving cover is still one deliberate move")
		await tile(hid)
		expect(r.player==hid and r.hiding(),"A map tap still enters the recess instead of trying to listen from outside")
	game.queue_free()
	await frames(3)
	print("Taking a listening beat through touch: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
