extends "res://tests/campaign_touch.gd"

func press_action(held: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = game.ENTER + game._scene_offset()
	event.pressed = held
	root.push_input(event,true)

func place_drawer() -> void:
	game.run._load_floor(1)
	game.run.has_ledger=false
	game.run.player=Vector2i(4,7)
	game.run.enemy=Vector2i(6,5)
	game.run.enemy_clock=3.0
	game.run.facing=Vector2i.RIGHT
	game._follow_floor()

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	place_drawer()
	var r=game.run
	press_action(true)
	await frames(42)
	expect(not r.has_ledger and r.target_signal==Run.TargetSignal.NONE,"Holding longer than a quick search has not finished, but has not caused a sound lead")
	game.notification(NOTIFICATION_APPLICATION_PAUSED)
	await frames(30)
	expect(not r.has_ledger and r.target_signal==Run.TargetSignal.NONE,"Backgrounding cannot finish a quiet search")
	game.notification(NOTIFICATION_APPLICATION_RESUMED)
	press_action(false)
	press_action(true)
	await frames(68)
	expect(r.has_ledger and r.target_signal==Run.TargetSignal.NONE,"Complete deliberate hold retrieves the ledger without starting an audible pursuit")
	press_action(false)
	place_drawer()
	press_action(true)
	await frames(24)
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = game.ENTER + game._scene_offset() + Vector2(-90,0)
	root.push_input(drag,true)
	press_action(false)
	await frames(52)
	expect(not r.has_ledger and r.target_signal==Run.TargetSignal.NONE,"Dragging away cancels the hold without becoming a noisy tap")
	place_drawer()
	press_action(true)
	await frames(48)
	press_action(false)
	expect(r.ledger_time==0.0 and r.target_signal==Run.TargetSignal.NONE,"Releasing an unfinished hold in the same target cancels instead of sounding the drawer")
	await frames(44)
	expect(not r.has_ledger,"Canceled hold cannot finish later as a quick search")
	place_drawer()
	press_action(true)
	await frames(8)
	press_action(false)
	await frames(42)
	expect(r.has_ledger and r.target_signal==Run.TargetSignal.NOISE,"A normal quick action still gets the ledger earlier and makes noise")
	game.queue_free()
	await frames(3)
	print("Quiet drawer trade-off through touch: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
