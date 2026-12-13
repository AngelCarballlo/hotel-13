extends "res://tests/campaign_touch.gd"

func hold(at: Vector2, duration: int) -> void:
	for down: bool in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=0
		e.position=at+game._scene_offset()
		e.pressed=down
		root.push_input(e,true)
		if down:
			await frames(duration)

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var r=game.run
	var arrival:=await travel(Vector2i(2,10),false) and await travel(Vector2i(3,10),false) and await reach("K") and await travel(Vector2i(5,15),false) and await reach("D")
	expect(arrival and r.level==1,"Fresh compact touch reaches the real lobby")
	if not arrival or not (await travel(Vector2i(2,12),false)):
		expect(false,"West linen route must be reachable")
		game.queue_free()
		await frames(3)
		quit(failures)
		return
	await tap(game.ENTER)
	var good:=await travel(Vector2i(2,9),false) and await travel(Vector2i(3,9),false) and await travel(Vector2i(4,9),false)
	if good:
		await hold(game.ENTER,39)
		good=await travel(Vector2i(4,8),false) and await travel(Vector2i(4,7),false)
	if good:
		var door:=Vector2i(3,7)
		var registry:=Vector2i(5,7)
		var opened:=Vector2i(4,8)
		await tap(game._pad_point(Vector2i.LEFT))
		expect(r.player==Vector2i(4,7) and r.nearby()==door and r.action_at(opened)=="shut","A failed west step faces the primary door, without stepping through it")
		if not game.has_method("alternate_touch_actions"):
			expect(false,"Pointer shows only the primary door; the equally reachable register has no alternate affordance")
		else:
			var choices: Array=game.alternate_touch_actions(r.nearby())
			expect(choices==[registry],"Exactly the ledger is marked alongside the primary, not the opened panel that means walk")
		await hold(game._at(Vector2(registry)),69)
		expect(r.has_ledger and not r.walkable(door),"Taking the marked alternative never opens the adjacent door")
		if game.has_method("alternate_touch_actions"):
			expect(game.alternate_touch_actions(r.nearby()).is_empty(),"A collected object loses the relevance cue")
		if await reach("F") and await reach("E"):
			expect(r.end_state=="escaped" and game.report_evidence_card().has_area(),"Continue the ordinary route past the real relay and escape with the registry")
	else:
		expect(false,"Real compact route reaches the point of three adjacent choices")
	game.queue_free()
	await frames(3)
	print("Adjacent alternate choices through touch: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
