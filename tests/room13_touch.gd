extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568) if OS.get_cmdline_user_args().has("small") else Vector2i(390,844)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	game.run.end_state="escaped"
	await tap(Vector2(195,435))
	expect(game.run.level==0,"Leaving without the ledger never offers a coda")
	if not game.run.has_method("follow_ledger"):
		expect(false,"The ledger still has no optional playable ending")
	else:
		game.run.has_ledger=true
		await tap(Vector2(195,435))
		expect(game.run.level==2 and game.run.end_state.is_empty() and not game.run.started,"The real result choice opens a separate wing without moving")
		var door: Vector2i=game.run.marker("T")
		expect(not game.run.interact(door),"Can't enter the numbered room from the stairs")
		await tile(game.run.marker("Q"))
		expect(game.run.end_state=="left","The stair is a playable choice to leave")
		await tap(Vector2(195,485))
		expect(game.run.level==0 and not game.run.has_ledger,"Leaving the coda returns to a clean run")
		game.run.has_ledger=true
		game.run.end_state="escaped"
		await tap(Vector2(195,435))
		var detour:=await travel(Vector2i(3,13),false) and await travel(Vector2i(3,9),false)
		if detour and await reach("T"):
			expect(game.run.end_state=="room13","An actual cover route reaches the room")
			expect(not game.run.interact(door),"The final action is one-time")
			if not game.has_method("mirror_tile"):
				expect(false,"The final image has no separate reflection timing")
			else:
				var early: int=game.mirror_tile()
				var body: Vector2i=game.run.player
				var facing: Vector2i=game.run.facing
				game.notification(NOTIFICATION_APPLICATION_PAUSED)
				await frames(24)
				expect(game.mirror_tile()==early,"The mirror remains at the same instant while backgrounded")
				game.notification(NOTIFICATION_APPLICATION_RESUMED)
				await frames(34)
				expect(game.mirror_tile()!=early and game.run.player==body and game.run.facing==facing,"The reflection turns without moving the real character")

			await tap(Vector2(195,485))
			expect(game.run.end_state.is_empty() and game.run.level==0,"The revealed room can always return to the original game")
	game.queue_free()
	await frames(3)
	print("Room 13 optional coda through touch: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
