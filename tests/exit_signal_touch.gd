extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var r=game.run
	if not game.has_method("exit_signal"):
		expect(false,"The stairwell doesn't tell you whether it can be opened")
	else:
		var stairs: Vector2i=r.goal()
		expect(game.exit_signal(stairs)==1 and game.exit_signal(Vector2i(2,2))==0,"Only the exit marker shows its locked signal")
		if await travel(Vector2i(2,10),false) and await travel(Vector2i(3,10),false) and await reach("K"):
			expect(r.has_key and game.exit_signal(stairs)==2,"Real key collection changes the stair signal")
			if await travel(Vector2i(5,15),false) and await reach("D"):
				var street: Vector2i=r.goal()
				expect(r.level==1 and game.exit_signal(street)==1,"The next floor has its own unpowered exit")
				if await reach("P"):
					expect(game.exit_signal(street)==2 and r.power,"Normal breaker makes the street indicator ready")
					if await reach("E"):
						expect(r.end_state=="escaped","The signals never override the original escape actions")
	game.queue_free()
	await frames(3)
	print("Exit signals through real touch: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
