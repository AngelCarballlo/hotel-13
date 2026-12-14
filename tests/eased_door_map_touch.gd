extends "res://tests/campaign_touch.gd"
const DOOR := Vector2i(3,10)

func press_action_at(p: Vector2, down: bool, finger := 5) -> void:
	if OS.get_cmdline_user_args().has("mouse"):
		if finger!=5:
			return
		var m:=InputEventMouseButton.new()
		m.button_index=MOUSE_BUTTON_LEFT
		m.position=p+game._scene_offset()
		m.pressed=down
		root.push_input(m,true)
		return
	var event := InputEventScreenTouch.new()
	event.index=finger
	event.position=p+game._scene_offset()
	event.pressed=down
	root.push_input(event,true)

func tap(at: Vector2) -> void:
	if not OS.get_cmdline_user_args().has("mouse"):
		await super.tap(at)
		return
	press_action_at(at,true)
	press_action_at(at,false)
	await frames(STEP_FRAMES)

func close_door() -> void:
	await tap(game.ENTER)

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var r=game.run
	if await travel(Vector2i(2,10),false):
		expect(r.nearby()==DOOR and r.action_at(DOOR)=="door","Actual touch walk reaches the service door")
		press_action_at(game._at(Vector2(DOOR)),true)
		await frames(9)
		press_action_at(game._at(Vector2(DOOR)),true,8)
		press_action_at(game._at(Vector2(DOOR)),false,8)
		await frames(3)
		expect(not r.walkable(DOOR) and r.easing_left>0.0,"Physical hold at the action starts but does not open yet")
		game.notification(NOTIFICATION_APPLICATION_PAUSED)
		await frames(45)
		expect(not r.walkable(DOOR) and r.easing_left==0.0,"Suspension cancels the real gesture")
		game.notification(NOTIFICATION_APPLICATION_RESUMED)
		press_action_at(game._at(Vector2(DOOR)),false)
		await frames(5)
		expect(not r.walkable(DOOR),"The old release after resume is harmless")
		var old_size: Vector2 = game.get_viewport_rect().size
		press_action_at(game._at(Vector2(DOOR)),true)
		await frames(12)
		expect(not r.walkable(DOOR) and r.easing_left>0.0,"A second hold is pending before rotation")
		root.size=Vector2i(568,320)
		await frames(40)
		expect(game.get_viewport_rect().size!=old_size,"The viewport really rotated")
		expect(not r.walkable(DOOR) and r.easing_left==0.0,"Rotation cancels a held door even without a platform cancel")
		root.size=Vector2i(320,568)
		await frames(4)
		press_action_at(game._at(Vector2(DOOR)),false)
		await frames(5)
		expect(not r.walkable(DOOR),"The previous finger release remains harmless after relayout")
		press_action_at(game._at(Vector2(DOOR)),true)
		await frames(8)
		press_action_at(game._at(Vector2(DOOR))+Vector2(70,0),false)
		await frames(12)
		expect(not r.walkable(DOOR),"Releasing outside cancels instead of opening")
		if not OS.get_cmdline_user_args().has("mouse"):
			press_action_at(game._at(Vector2(DOOR)),true)
			var swipe := InputEventScreenDrag.new()
			swipe.index = 5
			swipe.position = game._at(Vector2(DOOR)) + game._scene_offset() + Vector2(32,0)
			root.push_input(swipe,true)
			press_action_at(game._at(Vector2(DOOR)),false)
			await frames(9)
			expect(not r.walkable(DOOR),"Swiping out then releasing back on the tile does not open it")
		await tap(game._at(Vector2(DOOR)))
		expect(r.walkable(DOOR),"A familiar short touch still opens the door")
		await close_door()
		expect(not r.walkable(DOOR),"The existing close action remains available")
		var before:Vector2i=r.player
		press_action_at(game._at(Vector2(DOOR)),true)
		await frames(39)
		press_action_at(game._at(Vector2(DOOR)),false)
		expect(r.walkable(DOOR) and r.player==before,"Hold opens exactly once without taking a step")
		if await travel(DOOR,false) and await reach("K"):
			expect(r.has_key,"The quiet choice reaches the same real objective")
			if await travel(Vector2i(5,15),false) and await reach("D") and await reach("P") and await reach("E"):
				expect(r.end_state=="escaped","A live full campaign stays viable after the new input choice")
		else:
			expect(false,"Usable door route must still reach the key")
	game.queue_free()
	await frames(3)
	print("Held door input, cancellation and real route: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
