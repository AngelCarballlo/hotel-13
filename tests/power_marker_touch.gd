extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var r=game.run
	if not game.has_method("panel_marker"):
		expect(false,"The two current sources don't have distinct visual symbols")
	else:
		var lobby: bool=await travel(Vector2i(2,10),false) and await travel(Vector2i(3,10),false) and await reach("K")
		if lobby:
			lobby=await travel(Vector2i(5,15),false) and await reach("D")
		expect(lobby and r.level==1,"Touch reaches the real floor with the two current sources")
		if lobby and r.level==1:
			var quiet_panel: Vector2i=r.marker("P")
			var relay: Vector2i=r.marker("F")
			expect(game.panel_marker(quiet_panel)=="breaker" and game.panel_marker(relay)=="warning","A switch and a warning triangle distinguish the options without color")
			expect(game.panel_marker(r.goal())=="","Do not draw an electrical symbol on the exit")
			if await travel(relay,true):
				await tile(relay)
				expect(game.panel_marker(quiet_panel)=="powered" and game.panel_marker(relay)=="powered","Both options report when the line has power")
				expect(r.heard_target==relay and r.forced_sound,"The visual distinction does not change the emergency route's noise")
				if await reach("E"):
					expect(r.end_state=="escaped","The real shortcut is still playable from the start")
	game.queue_free()
	await frames(3)
	print("Breaker and relay visual states through touch: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
