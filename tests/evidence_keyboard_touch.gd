extends "res://tests/guest_ledger_touch.gd"

func test_title() -> String:
	return "The evidence offer can be played from a keyboard"

func press_key(keycode: Key) -> void:
	for held in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = keycode
		event.pressed = held
		root.push_input(event,true)
	await frames(10)

func after_evidence() -> void:
	if OS.get_cmdline_user_args().has("restart"):
		await press_key(KEY_DOWN)
		expect(game.run.end_state=="escaped" and game.run.has_ledger,"Selecting restart does not discard the ledger yet")
		await press_key(KEY_SPACE)
		expect(game.run.level==0 and not game.run.has_ledger,"The explicit restart is still available from keyboard")
		return
	if OS.get_cmdline_user_args().has("up"):
		await press_key(KEY_DOWN)
		await press_key(KEY_UP)
		expect(game.run.end_state=="escaped" and game.run.has_ledger,"Changing the focus has no story action")
	await press_key(KEY_ENTER)
	expect(game.run.level==2 and game.run.has_ledger and game.run.end_state.is_empty(),
		"Enter follows the optional register; it must not silently erase the evidence")
	if game.run.level!=2:
		return
	if OS.get_cmdline_user_args().has("lamp"):
		if await travel(Vector2i(3,13),false) and await travel(Vector2i(3,9),false) and await reach("T"):
			expect(game.run.end_state=="room13","The covered path reaches the real room")
			await press_key(KEY_SPACE)
			expect(game.run.end_state=="room13" and not game.room_light_on,"Space turns off the lamp without restarting")
			if not game.has_method("room_imprint_visible"):
				expect(false,"There is no optional glass discovery")
			else:
				expect(not game.room_imprint_visible(),"Darkness alone does not inspect the glass")
				await tap(Vector2(195,370))
				expect(game.room_imprint_visible(),"Examine dark glass to reveal the marked register entry")
				if OS.get_cmdline_user_args().has("hatch"):
					await exercise_hatch()
					return
			await press_key(KEY_SPACE)
			expect(game.run.end_state=="room13" and game.room_light_on,"Space restores the lamp")
			if game.has_method("room_imprint_visible"):
				expect(not game.room_imprint_visible(),"The lamp washes the imprint away")
				await tap(Vector2(280,369))
				expect(not game.room_imprint_visible(),"Darkness restores only the glint")
				await press_key(KEY_UP)
				expect(game.room_imprint_visible(),"Keyboard examination and touch lamp reach the same clue")
			await press_key(KEY_ENTER)
			expect(game.run.level==0,"Enter retains its explicit restart")
		return
	await tile(game.run.marker("Q"))
	expect(game.run.end_state=="left","The original leave choice is still there after keyboard entry")
	await press_key(KEY_ENTER)
	expect(game.run.level==0 and not game.run.has_ledger,"A normal completed ending keeps its one-key restart")

func exercise_hatch() -> void:
	await tap(Vector2(195,435))
	if not ("hatch_overlay" in game) or not is_instance_valid(game.hatch_overlay):
		expect(false,"The inspected glass offers an explicit optional hatch")
		await tap(Vector2(195,485))
		return
	var was_quiet: bool = game.quiet
	await press_key(KEY_M)
	expect(game.quiet!=was_quiet and game.hatch_overlay.hatch.turns==0,"Mute still works in hatch without spending a beat")
	await press_key(KEY_M)
	await tap(Vector2(75,115))
	expect(game.run.end_state=="room13" and game.hatch_overlay==null,"Retreat returns to the intact room and its prior ending")
	await press_key(KEY_E)
	var hatch = game.hatch_overlay.hatch
	await tap(Vector2(111,245))
	await tap(Vector2(165,245))
	expect(hatch.exposed and not hatch.rubbing,"Ignored lamp timing costs the proof but not the original ending")
	await tap(Vector2(58,245))
	await tap(Vector2(58,299))
	for x in [1,2,3,4,5]:
		await tap(Vector2(58+54*x,299))
	await tap(Vector2(328,245))
	expect(hatch.finished and not hatch.rubbing,"Exposure still permits the covered exit, but proof is lost")
	await tap(Vector2(195,500))
	expect(not game.hatch_overlay.hatch.exposed,"Retry restores an unspoiled attempt")
	await tap(Vector2(111,245))
	await tap(Vector2(90,409))
	for x in [2,3,4,5]:
		await tap(Vector2(58+54*x,245))
	hatch = game.hatch_overlay.hatch
	expect(hatch.finished and hatch.rubbing and hatch.turns==6,"Timed touches complete the optional path with readable proof")
	await tap(Vector2(75,115))
	expect(game.run.end_state=="room13","Returning preserves the original room finale")
	await press_key(KEY_ENTER)
	expect(game.run.level==0,"Original Enter restart is still available")
