extends "res://tests/campaign_touch.gd"

var cadence := 10

func tap(at: Vector2) -> void:
	for pressed in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = at+game._scene_offset()
		event.pressed = pressed
		root.push_input(event,true)
	await frames(cadence)

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var r=game.run
	var good=await travel(Vector2i(3,14),false)
	if good:
		var at: Vector2 = game._at(Vector2(3,13))
		var input := InputEventScreenTouch.new()
		input.index=0
		input.position=at+game._scene_offset()
		input.pressed=true
		root.push_input(input,true)
		await frames(37)
		input.pressed=false
		root.push_input(input,true)
		good=await travel(Vector2i(2,10),false) and await travel(Vector2i(3,10),false) and await reach("K")
	if good:
		print("KEY ",r.player," guard=",r.enemy," notice=",game.notice_for)
		expect(r.has_key and game.notice_for>0.0,"Physical key starts a fresh visible notice")
		cadence=1
		for at in [Vector2i(5,8),Vector2i(6,10),Vector2i(10,10),Vector2i(10,13)]:
			good=good and await travel(at,false)
		good=good and await reach("D")
	await frames(2)
	print("FLOOR ",r.level," player=",r.player," notice=",game.notice," / ",game.notice_for," end=",r.end_state)
	expect(good and r.level==1 and r.end_state.is_empty(),"Rapid actual route takes stairs")
	expect(game.notice_for==0.0,"The new floor does not display an old-floor notice")
	game.queue_free()
	await frames(3)
	quit(failures)
