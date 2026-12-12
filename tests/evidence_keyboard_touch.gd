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
