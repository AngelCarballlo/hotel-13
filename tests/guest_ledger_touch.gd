extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size = Vector2i(320,568) if OS.get_cmdline_user_args().has("small") else Vector2i(390,844)
	game = APP.instantiate()
	game.quiet = true
	game.score.enabled = false
	root.add_child(game)
	await frames(3)
	var arrival := await travel(Vector2i(2,10),false) and await travel(Vector2i(3,10),false) and await reach("K")
	if arrival:
		arrival = await travel(Vector2i(5,15),false) and await reach("D")
	expect(arrival and game.run.level==1,"Actual touch arrives in the lobby")
	if arrival:
		var prepared := await open_route()
		if prepared:
			var drawer: Vector2i = game.run.marker("R")
			expect(game._action_copy("ledger").contains("registro"),"The drawer has a recognizable action before opening")
			await tile(drawer)
			expect(game.run.ledger_time>0.0 and not game.run.has_ledger,"A tap starts the search rather than instantly collecting")
			var left: float = game.run.ledger_time
			game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
			await frames(24)
			expect(is_equal_approx(left,game.run.ledger_time) and not game.run.has_ledger,"Backgrounding cannot finish a drawer or run the danger clock")
			game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
			await frames(46)
			expect(game.run.has_ledger and game.run.ledger_time==0.0,"Waiting while the decoy is active retrieves the ledger")
			if await reach("P") and await reach("E"):
				expect(game.run.end_state=="escaped","The standard breaker and exit still work after the detour")
				expect(game.has_method("_escape_caption") and game._escape_caption().contains("Habitación 13"),"The evidence ending pays off the risk")
				var caption_rect: float = ThemeDB.fallback_font.get_string_size(game._escape_caption(),HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
				expect(caption_rect<=280,"The evidence caption fits the result card")
				await after_evidence()
				expect(game.run.level==0 and not game.run.has_ledger and game.run.ledger_time==0.0,"Retry resets the ledger and its action")
	game.queue_free()
	await frames(2)
	print(test_title(), ": ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)

func test_title() -> String:
	return "Guest ledger through touch"

func open_route() -> bool:
	var prepared := await travel(Vector2i(4,14),false)
	if prepared:
		await tile(Vector2i(4,13))
		expect(game.run.forced_sound,"A real bell distracts the watcher toward the west")
		prepared = await travel(Vector2i(6,13),false) and await travel(Vector2i(6,7),false)
	return prepared

func after_evidence() -> void:
	await tap(game.replay_target().get_center())
