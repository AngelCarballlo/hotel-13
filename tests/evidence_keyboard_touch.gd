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
	await tile(game.run.marker("Q"))
	expect(game.run.end_state=="left","The original leave choice is still there after keyboard entry")
	await press_key(KEY_ENTER)
	expect(game.run.level==0 and not game.run.has_ledger,"A normal completed ending keeps its one-key restart")
