extends "res://tests/evidence_keyboard_touch.gd"

func test_title() -> String:
	return "The hatch commits one intentional tap, not a lost touch"

func hold(at: Vector2, down: bool, finger := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.position=at+game._scene_offset()
	e.index=finger
	e.pressed=down
	root.push_input(e,true)

func swipe(at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.position=at+game._scene_offset()
	e.index=0
	root.push_input(e,true)

func after_evidence() -> void:
	await tap(Vector2(195,435))
	if not (await travel(Vector2i(3,13),false) and await travel(Vector2i(3,9),false) and await reach("T")):
		expect(false,"Fresh covered route must reach Room 13")
		return
	await tap(Vector2(280,369))
	await frames(12)
	await tap(Vector2(195,370))
	await tap(Vector2(195,435))
	if not is_instance_valid(game.hatch_overlay):
		expect(false,"Dark inspection must open the real hatch")
		return
	var model=game.hatch_overlay.hatch
	await tap(Vector2(111,245))
	expect(model.turns==1 and model.rubbing,"A real tap reaches the lit grille with rubbing intact")

	hold(Vector2(270,409),true)
	expect(model.rubbing,"Touchdown alone cannot spend the proof")
	swipe(Vector2(179,352))
	hold(Vector2(270,409),false)
	expect(model.turns==1 and model.rubbing,"A swiped, then returned finger cannot spend proof")

	hold(Vector2(90,409),true)
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(9)
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	hold(Vector2(90,409),false)
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	hold(Vector2(90,409),false)
	expect(model.turns==1 and model.rubbing,"Background and focus interruptions preserve the beat and ignore orphan release")

	hold(Vector2(90,409),true)
	hold(Vector2(270,409),true,1)
	hold(Vector2(270,409),false,1)
	expect(model.turns==1 and model.rubbing,"A second finger cannot hijack the current touch")
	hold(Vector2(90,409),false)
	expect(model.turns==2 and model.rubbing,"A fresh intentional wait costs exactly one beat")
	if model.turns!=2 or not model.rubbing:
		await tap(Vector2(75,115))
		await tap(Vector2(195,485))
		return

	for x in [2,3,4,5]:
		await tap(Vector2(58+54*x,245))
	expect(model.finished and model.rubbing,"Same intentional timings still earn readable proof")
	await tap(Vector2(75,115))
	expect(game.room_receipt==2,"Receipt returns to Room 13 after a paused run")
	await tap(Vector2(195,485))
