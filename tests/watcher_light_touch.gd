extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size = Vector2i(320,568) if OS.get_cmdline_user_args().has("small") else Vector2i(390,844)
	game = APP.instantiate()
	game.quiet = true
	game.score.enabled = false
	root.add_child(game)
	await frames(3)
	game.run.enemy = Vector2i(9,4)
	game.run.player = Vector2i(10,5)
	if not game.has_method("watcher_hint_tiles"):
		expect(false,"The actual scene does not draw the watcher footprint")
		game.queue_free()
		await frames(2)
		quit(1)
		return
	var watched := Vector2i(9,5)
	var safe := Vector2i(10,5)
	expect(watched in game.watcher_hint_tiles() and safe not in game.watcher_hint_tiles(),"The real scene previews danger before moving")
	await tap(game._pad_point(Vector2i.LEFT))
	expect(game.run.player==watched and game.run.visible_watch,"A real tap into the previewed cell is detected")
	await tap(game._pad_point(Vector2i.RIGHT))
	expect(game.run.player==safe and not game.run.visible_watch,"One tap back into cover clears the visible alert")
	game.run.player = game.run.marker("H")
	expect(game.run.player not in game.watcher_hint_tiles(),"The refuge is not painted dangerous")
	game.run.player = game.run.marker("@")
	expect(game.watcher_hint_tiles().is_empty(),"No floor overlay when the watcher is far from the player")
	game.queue_free()
	await frames(2)
	print("Watcher floor light through touch: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
