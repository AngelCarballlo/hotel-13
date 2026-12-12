extends "res://tests/campaign_touch.gd"

const PANEL := Vector2i(4,8)
const SOUTH := Vector2i(4,9)
const NORTH := Vector2i(4,7)

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var r = game.run
	r._load_floor(1)
	r.player=SOUTH
	r.enemy=Vector2i(11,5)
	r.enemy_clock=3.0
	expect(r.cell(PANEL)=="V" and r.action_at(PANEL)=="door" and not r.walkable(PANEL),"The lobby offers a closed secondary route without changing the existing path")
	await tap(game._pad_point(Vector2i.UP))
	expect(r.player==SOUTH,"Walking into the closed panel does not slip through")
	if r.cell(PANEL)=="V":
		var e:=InputEventScreenTouch.new()
		e.index=1
		e.position=game.ENTER+game._scene_offset()
		e.pressed=true
		root.push_input(e,true)
		await frames(12)
		expect(r.easing_door==PANEL and not r.walkable(PANEL),"The panel stays shut at a partial quiet hold")
		await frames(29)
		expect(r.walkable(PANEL) and r.walkable(PANEL,true) and r.event=="eased_door","Careful opening creates a two-way passage, even for the watcher")
		e.pressed=false
		root.push_input(e,true)
		await tap(game.ENTER)
		expect(r.action_at(PANEL)=="door" and not r.walkable(PANEL),"The panel can be closed from the south approach")
		await tap(game.ENTER)
		expect(r.walkable(PANEL) and r.event=="door","A fresh short tap opens like the ordinary door")
		await tap(game._pad_point(Vector2i.UP))
		await tap(game._pad_point(Vector2i.UP))
		expect(r.player==NORTH and not r.has_ledger and not r.power,"Two distinct taps cross without earning progress for free")
		await tap(game.ENTER)
		expect(r.ledger_time>0.0 and not r.has_ledger,"Reaching the drawer still requires its own separate action")
		await frames(46)
		expect(r.has_ledger and not r.power,"The panel route can still earn the ledger through its real wait")
	game.queue_free()
	await frames(3)
	print("Service panel touch: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
