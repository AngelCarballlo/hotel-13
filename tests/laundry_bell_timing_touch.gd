extends "res://tests/campaign_touch.gd"

const BELL := Vector2i(3,13)
var rang_at := Run.NONE

func frames(count: int) -> void:
	for i in range(count):
		await process_frame
		if rang_at==Run.NONE and is_instance_valid(game) and game.run.level==0 and game.run.forced_sound and game.run.heard_target==BELL:
			rang_at = game.run.player

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var r=game.run
	if await travel(Vector2i(3,14),false):
		expect(r.nearby()==BELL,"The live laundry encounter selects the bell")
		for pressed in [true,false]:
			var e:=InputEventScreenTouch.new()
			e.index=0
			e.position=game.ENTER+game._scene_offset()
			e.pressed=pressed
			root.push_input(e,true)
			if pressed:
				await frames(37)
		expect(r.armed_bell==BELL and not r.forced_sound and game.bell_face(BELL)==1,"Holding winds the lower laundry bell silently")
		var good:=await travel(Vector2i(2,10),false) and await travel(Vector2i(3,10),false) and await reach("K")
		expect(good and r.has_key and rang_at!=Run.NONE and r.dist(rang_at,BELL)>1 and game.bell_face(BELL)==2,"The delayed bell rings only after moving away to get the key")
		for at in [Vector2i(5,8),Vector2i(6,10),Vector2i(10,10),Vector2i(10,13)]:
			good=good and await travel(at,false)
		good=good and await reach("D")
		expect(good and r.level==1 and r.armed_bell==Run.NONE and not r.forced_sound,"The actual central stairs work and no bell state leaks upstairs")
		if good:
			good=await reach("P") and await reach("E")
			expect(good and r.end_state=="escaped","The delayed route reaches the actual street")
	game.queue_free()
	await frames(3)
	print("Laundry timing through touch: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
