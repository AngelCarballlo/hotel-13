extends "res://tests/campaign_touch.gd"

var saw_danger := false
func frames(count: int) -> void:
	for i in range(count):
		await process_frame
		if is_instance_valid(game) and game.run.level==1 and game.run.power and game.run.visible_watch:
			saw_danger = true

func exercise() -> void:
	root.size = Vector2i(320,568) if OS.get_cmdline_user_args().has("small") else Vector2i(390,844)
	game = APP.instantiate()
	game.quiet = true
	game.score.enabled = false
	root.add_child(game)
	await frames(3)
	# Follow the proven laundry corridor; the fork being tested starts upstairs.
	var can_start: bool = await travel(Vector2i(2,10),false) and await travel(Vector2i(3,10),false) and await reach("K")
	if can_start:
		can_start = await travel(Vector2i(5,15),false) and await reach("D")
	expect(can_start and game.run.level==1,"Touch reaches the lobby from the first floor")
	if can_start and game.run.level==1:
		var relay: Vector2i = game.run.marker("F")
		if await travel(relay,true):
			if not game.has_method("_action_copy"):
				expect(false,"The relay needs a distinct pre-activation warning in the real HUD")
			else:
				expect(game._action_copy("emergency_power").contains("ruido"),"The panel warns of noise before activating")
			await tile(relay)
			expect(game.run.power and game.run.forced_sound and game.run.heard_target==relay,"Direct touch activates the service relay and its audible distraction")
			expect(game.notice.contains("ruido"),"The visible confirmation names the noise")
			if await reach("E"):
				expect(game.run.end_state=="escaped","A full no-teleport playthrough escapes via the west shortcut")
				expect(saw_danger,"The faster route is winnable even though the alarm also exposes the player")
				await tap(Vector2(195,485))
				expect(game.run.level==0 and not game.run.power and not game.run.forced_sound,"Retry consumes the old route and alarm")
	game.queue_free()
	await frames(2)
	print("Hotel service route through touch: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
