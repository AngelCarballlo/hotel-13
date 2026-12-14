extends "res://tests/evidence_keyboard_touch.gd"

func test_title() -> String:
	return "The glass reacts before revealing the room entry"

func after_evidence() -> void:
	await tap(Vector2(195,435))
	if not (await travel(Vector2i(3,13),false) and await travel(Vector2i(3,9),false) and await reach("T")):
		expect(false,"Fresh covered route reaches Room 13")
		return
	await frames(36)
	var r=game.run
	var at: Vector2i=r.player
	await tap(Vector2(195,370))
	if not game.has_method("room_glare_visible"):
		expect(false,"Touching the correct glass with light on currently has no feedback")
	else:
		expect(game.room_glare_visible() and not game.room_imprint_visible() and r.player==at,"Lit glass reflects lamp briefly, without revealing the print or moving")
		game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		await frames(35)
		expect(game.room_glare_visible(),"Inactive frames cannot run out the reflection")
		game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		await frames(35)
		expect(not game.room_glare_visible(),"Lamp reflection fades on its own")
		await press_key(KEY_UP)
		expect(game.room_glare_visible() and not game.room_imprint_visible(),"Keyboard examines the same glass without revealing the print")
	await tap(Vector2(312,396))
	expect(not game.room_light_on and game.run.player==at,"The bedside light is reachable at its lit edge without moving")
	await frames(10)
	expect(not game.room_imprint_visible(),"Darkness reveals only a clue to inspect, not the imprint itself")
	if game.has_method("room_glare_visible"):
		expect(not game.room_glare_visible(),"Switching off the bedside lamp removes the reflected glare")
	await tap(Vector2(195,370))
	expect(game.room_imprint_visible() and r.end_state=="room13","An intentional dark look reads the same physical clue")
	await tap(Vector2(195,485))
	expect(game.run.level==0,"Restart is still explicit")
	if game.has_method("room_glare_visible"):
		expect(not game.room_glare_visible(),"The next visit cannot inherit a visual response")
