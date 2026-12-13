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
	var door:=Vector2i(3,10)
	var panel:=Vector2i(4,8)
	var arrived:=await travel(Vector2i(2,10),false)
	if arrived:
		await tile(door)
		await tile(door)
		expect(r.player==door and r.walkable(door),"Actual tap crosses the open physical laundry door")
		expect(r.action_at(door).is_empty() and r.nearby()!=door,"The UI cannot offer to close a door around the player")
		await tap(game._pad_point(Vector2i.RIGHT))
		expect(r.player==Vector2i(4,10) and r.nearby()==door and r.action_at(door)=="shut","Walking clear immediately restores the real close action")
		await tap(game.ENTER)
		expect(not r.walkable(door),"Closing behind actually blocks the same map tile")
		arrived=await reach("K") and await travel(Vector2i(5,15),false) and await reach("D")
	expect(arrived and r.level==1,"Same real run keeps the intact key-to-lobby route")
	if arrived and await travel(Vector2i(2,12),false):
		await tap(game.ENTER)
		if await travel(Vector2i(2,9),false) and await travel(Vector2i(3,9),false) and await travel(Vector2i(4,9),false):
			await hold(game.ENTER,39)
			await tile(panel)
			expect(r.player==panel and r.walkable(panel) and r.action_at(panel).is_empty(),"Stepping through the real open sliding panel likewise hides the impossible close action")
			await tap(game._pad_point(Vector2i.UP))
			if r.player==Vector2i(4,7):
				await hold(game._at(Vector2(r.marker("R"))),69)
				expect(r.has_ledger and r.nearby()==panel and r.action_at(panel)=="shut","With a free threshold, Panel close is offered after obtaining evidence")
				await tap(game.ENTER)
				expect(not r.walkable(panel),"Closing the unoccupied sliding panel truly blocks it on the map")
				if await reach("F") and await reach("E"):
					expect(r.end_state=="escaped" and game.report_evidence_card().has_area(),"Returning via the side completes the original live route")
	# A controlled different doorway occupancy verifies guard rules, not a second campaign.
	r._load_floor(1)
	r.player=Vector2i(4,9)
	r.enemy=panel
	r.doors[panel]=true
	r.enemy_clock=3.0
	game._follow_floor()
	expect(r.action_at(panel).is_empty() and r.nearby()!=panel and r.walkable(panel),"A guard holding an open threshold hides the impossible close without blocking its geometry")
	await tap(game.ENTER)
	expect(r.walkable(panel),"No UI command can close a panel onto the guard")
	game.queue_free()
	await frames(3)
	print("Occupied doors and real close behind through touch: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
