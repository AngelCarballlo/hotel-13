extends "res://tests/carried_receipt_touch.gd"

func test_title() -> String:
	return "A lost touch cannot erase the genuinely earned wagon signature"

func touch(at: Vector2,held: bool,index := 8,cancelled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.position = at+game._scene_offset()
	event.index = index
	event.pressed = held
	event.canceled = cancelled
	root.push_input(event,true)

func signed_evidence() -> bool:
	return game.run.end_state=="left" and game.withdrawal_receipt_line()=="Vagón 06 · Muelle Norte · A. Lago"

func tap(at: Vector2) -> void:
	if signed_evidence() and game.replay_target().has_point(at):
		var away := Vector2(32,640)
		touch(at,true)
		var still_here := signed_evidence()
		var drag := InputEventScreenDrag.new()
		drag.index = 8
		drag.position = away+game._scene_offset()
		root.push_input(drag,true)
		touch(at,false)
		expect(still_here and signed_evidence(),"A swipe beginning in replay and returning to it does not erase signed evidence")
		if not signed_evidence():
			return
		touch(at,true)
		touch(at,true,1)
		touch(at,false,1)
		expect(signed_evidence(),"A second finger cannot commit someone else's replay")
		touch(at,false,8,true)
		expect(signed_evidence(),"OS cancellation preserves the actual signature")
		touch(at,true)
		game.notification(NOTIFICATION_APPLICATION_PAUSED)
		game.notification(NOTIFICATION_APPLICATION_RESUMED)
		touch(at,false)
		expect(signed_evidence(),"A resumed orphan release cannot restart the run")
		touch(at,true)
		var old_size: Vector2i = root.size
		var old_view: Vector2 = game.get_viewport_rect().size
		root.size=Vector2i(old_size.y,old_size.x)
		await frames(4)
		expect(game.get_viewport_rect().size!=old_view,"Viewport really relayouts during the pressed replay")
		touch(at,false)
		expect(signed_evidence(),"A release in the relocated replay hit box cannot erase the report")
		root.size=old_size
		await frames(4)
	await super.tap(at)
