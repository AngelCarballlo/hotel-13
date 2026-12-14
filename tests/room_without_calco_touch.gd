extends "res://tests/wound_bell_campaign_touch.gd"

func test_title() -> String:
	return "Room 13 has an actual way back without collecting a calco"

func exercise_room_light() -> void:
	var r = game.run
	var at: Vector2i = r.player
	var guard: Vector2i = r.enemy
	var beat: float = r.enemy_clock
	expect(not game.room_receipt_card().has_area(),"Opening the room alone has not collected a calco")
	if OS.get_cmdline_user_args().has("escape"):
		var key := InputEventKey.new()
		key.physical_keycode = KEY_ESCAPE
		key.pressed = true
		root.push_input(key,true)
		await frames(STEP_FRAMES)
	else:
		await tap(game.ROOM_RETURN.get_center())
	expect(r.level==2 and r.end_state.is_empty() and not r.started and r.get("returning_to_street")==true,"The room can be left without earning the optional paper")
	if not r.end_state.is_empty():
		await tap(game.replay_target().get_center())
		return
	expect(r.player==at and r.enemy==guard and r.enemy_clock==beat,"Leaving preserves the threshold and does not spend a patrol step")
	expect(r.cell(Vector2i(5,11))=="#" and not game.platform_tag and not game.room_dispatch,"No calco gives no corridor shortcut or dispatch")
	expect(r.has_ledger and not game.room_receipt_card().has_area(),"Leaving still carries the actual book and nothing else")
	if await travel(Vector2i(3,9),false) and await travel(Vector2i(3,13),false) and await reach("Q"):
		expect(r.end_state=="left" and game.withdrawal_evidence_card().has_area(),"The physical old way reaches the street with the book")
		expect(game.withdrawal_receipt_line().is_empty(),"No unearned clue is presented at the street")
	await tap(game.replay_target().get_center())
