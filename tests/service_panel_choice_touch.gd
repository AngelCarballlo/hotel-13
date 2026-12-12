extends "res://tests/campaign_touch.gd"

const SOUTH := Vector2i(4,9)
const SHORT := [Vector2i(4,8),Vector2i(4,7)]
const LONG := [Vector2i(3,9),Vector2i(2,9),Vector2i(2,8),Vector2i(2,7),Vector2i(3,7),Vector2i(4,7)]

func press(at:Vector2,down:bool) -> void:
	var e:=InputEventScreenTouch.new()
	e.position=at+game._scene_offset()
	e.index=0
	e.pressed=down
	root.push_input(e,true)

func step(at:Vector2i) -> void:
	var p:Vector2=game._pad_point(at-game.run.player)
	press(p,true)
	press(p,false)
	await frames(8)

func try_route(enemy:Vector2i,clock:float,index:int,shortcut:bool) -> bool:
	var r = game.run
	r._load_floor(1)
	r.player=SOUTH
	r.enemy=enemy
	r.enemy_clock=clock
	r.patrol_index=index
	r.started=true
	game._follow_floor()
	var path: Array = SHORT if shortcut else LONG
	for at: Vector2i in path:
		if r.action_at(at)=="door":
			press(game.ENTER,true)
			await frames(37)
			press(game.ENTER,false)
		if not r.end_state.is_empty() or not r.walkable(at):
			return false
		await step(at)
		if r.player!=at:
			return false
	if not r.end_state.is_empty():
		return false
	press(game.ENTER,true)
	press(game.ENTER,false)
	await frames(43)
	return r.has_ledger and r.end_state.is_empty()

func exercise()->void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var traces := []
	for spec: Array in [[Vector2i(5,2),.08,0],[Vector2i(4,4),.40,3]]:
		var fast:=await try_route(spec[0],spec[1],spec[2],true)
		var long_way:=await try_route(spec[0],spec[1],spec[2],false)
		traces.append([fast,long_way])
	expect(traces==[[true,false],[false,true]],"Same patrol snapshots give different surviving paths: "+str(traces))
	game.queue_free()
	await frames(3)
	print("Service-panel route choice: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
