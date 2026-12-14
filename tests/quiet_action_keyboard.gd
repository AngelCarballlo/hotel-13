extends "res://tests/guest_ledger_touch.gd"

func quiet_key(down: bool, repeat := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode=KEY_SPACE
	e.shift_pressed=down
	e.pressed=down
	e.echo=repeat
	root.push_input(e,true)

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var r=game.run
	var arrival:=await travel(Vector2i(2,10),false) and await travel(Vector2i(3,10),false) and await reach("K") and await travel(Vector2i(5,15),false) and await reach("D")
	expect(arrival and r.level==1,"Actual compact inputs reach the live lobby")
	if not arrival or not await open_route():
		expect(false,"Actual route reaches the drawer")
		game.queue_free()
		await frames(3)
		quit(failures)
		return
	var drawer:Vector2i=r.marker("R")
	expect(r.nearby()==drawer,"The register is the active action before a deliberate hold")
	quiet_key(true)
	expect(r.easing_door==drawer and r.ledger_time==0.0,"Shift+Space starts the deliberate search, not a noisy quick search")
	await frames(5)
	quiet_key(false)
	expect(not r.has_ledger and r.ledger_time==0.0 and r.easing_door==Run.NONE,"Releasing early cancels without falling back to loud use")

	quiet_key(true)
	await frames(4)
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	quiet_key(false)
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await frames(10)
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	quiet_key(false)
	expect(not r.has_ledger and r.ledger_time==0.0 and r.easing_door==Run.NONE,"Background resets the pending hold and orphan key-up is harmless")
	quiet_key(true)
	await frames(33)
	var progress: float=r.easing_left
	quiet_key(true,true)
	expect(progress>0.0 and is_equal_approx(r.easing_left,progress),"Keyboard auto-repeat cannot reset or commit the hold")
	await frames(36)
	quiet_key(false)
	expect(r.has_ledger and r.ledger_time==0.0,"Deliberate keyboard hold obtains the actual register")
	if await reach("P") and await reach("E"):
		expect(r.end_state=="escaped" and game.report_evidence_card().has_area(),"Continue the same route through the ordinary breaker and real report")
		await tap(Vector2(195,435))
		expect(r.level==2,"The original optional return still works")
		await tile(r.marker("Q"))
		expect(r.end_state=="left","You can leave without continuing")
	# Additional isolated positions exercise the same chord on the other two
	# already-built slow actions without changing the route under test above.
	r._load_floor(0)
	r.player=Vector2i(2,10)
	r.facing=Vector2i.RIGHT
	r.enemy_clock=3.0
	game._follow_floor()
	var door:=Vector2i(3,10)
	quiet_key(true)
	await frames(12)
	var old_size: Vector2 = game.get_viewport_rect().size
	root.size=Vector2i(568,320)
	await frames(32)
	expect(game.get_viewport_rect().size!=old_size,"The viewport rotates during the deliberate key hold")
	quiet_key(false)
	root.size=Vector2i(320,568)
	await frames(4)
	expect(r.action_at(door)=="shut" and r.event=="eased_door" and r.player==Vector2i(2,10),"The same deliberate key opens a real door quietly without moving")

	r._load_floor(1)
	r.player=Vector2i(4,14)
	r.facing=Vector2i.UP
	r.enemy_clock=3.0
	game._follow_floor()
	quiet_key(true)
	await frames(40)
	quiet_key(false)
	expect(r.armed_bell==Run.WINDABLE_BELL and r.bell_left>0.0 and not r.forced_sound,"The same deliberate key winds the lobby bell rather than ringing immediately")

	game.queue_free()
	await frames(2)
	print("Keyboard quiet use and compact route: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
