extends "res://tests/campaign_touch.gd"

const BELL:=Vector2i(4,13)

func press(held:bool,canceled:=false) -> void:
	var e:=InputEventScreenTouch.new()
	e.position=game.ENTER+game._scene_offset()
	e.index=0
	e.pressed=held
	e.canceled=canceled
	root.push_input(e,true)

func _fixture() -> void:
	game.run._load_floor(1)
	game.run.player=Vector2i(4,12)
	game.run.enemy=Vector2i(9,8)
	game.run.enemy_clock=3.0
	game.run.facing=Vector2i.DOWN
	game._follow_floor()

func exercise()->void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	_fixture()
	var r=game.run
	if not ("armed_bell" in r):
		expect(false,"The lobby bell can't be delayed")
	else:
		press(true)
		await frames(15)
		press(false,true)
		expect(r.armed_bell==Run.NONE and not r.spent_bells.has(BELL),"A canceled hold does not spend the bell")
		press(true)
		await frames(39)
		press(false)
		expect(r.armed_bell==BELL and r.bell_left>.44 and not r.forced_sound and r.spent_bells.has(BELL),"Holding winds it without yet drawing the patrol")
		var before:float=r.bell_left
		game.notification(NOTIFICATION_APPLICATION_PAUSED)
		await frames(18)
		game.notification(NOTIFICATION_APPLICATION_RESUMED)
		expect(is_equal_approx(before,r.bell_left),"Paused visible time never spends the delay")
		await tap(game._pad_point(Vector2i.LEFT))
		expect(r.player==Vector2i(3,12) and r.armed_bell==BELL,"A real thumb step can leave before the ring")
		await frames(61)
		expect(r.armed_bell==Run.NONE and r.forced_sound and r.heard_target==BELL and r.event=="bell","Delayed ring pulls toward the original position, once")
		_fixture()
		await tap(game.ENTER)
		expect(r.armed_bell==Run.NONE and r.forced_sound and r.heard_target==BELL,"Quick tapping has the familiar immediate outcome")
	game.queue_free()
	await frames(3)
	print("Wind the lobby bell through touch: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
