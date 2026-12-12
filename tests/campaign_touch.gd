extends SceneTree

const APP = preload("res://escape/main.tscn")
const Run = preload("res://escape/escape_run.gd")
const STEP_FRAMES := 10
var game
var failures := 0

func _initialize() -> void:
	exercise.call_deferred()

func expect(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",detail)

func frames(count: int) -> void:
	for i in range(count):
		await process_frame

func tap(at: Vector2) -> void:
	for pressed in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = at+game._scene_offset()
		event.pressed = pressed
		root.push_input(event,true)
	await frames(STEP_FRAMES)

func tile(at: Vector2i) -> void:
	await tap(game._at(Vector2(at)))

func route_to(goal: Vector2i, adjacent: bool) -> Array[Vector2i]:
	var current: Vector2i = game.run.player
	var queue: Array[Vector2i] = [current]
	var from: Dictionary = {current:Run.NONE}
	var read := 0
	while read<queue.size():
		var at := queue[read]
		read += 1
		if at==goal or (adjacent and game.run.dist(at,goal)==1):
			var route: Array[Vector2i] = []
			while at!=current:
				route.push_front(at)
				at = from[at]
			return route
		for vector: Vector2i in Run.DIRECTIONS:
			var next := at+vector
			if (not adjacent or next!=goal) and next!=game.run.enemy and not from.has(next) and (game.run.walkable(next) or game.run.cell(next)=="+"):
				from[next] = at
				queue.append(next)
	return []

func travel(goal: Vector2i, adjacent: bool) -> bool:
	for n in range(90):
		if not game.run.end_state.is_empty():
			expect(false,"Run ended before "+str(goal)+" at "+str(game.run.player))
			return false
		if game.run.dist(game.run.player,goal)==(1 if adjacent else 0):
			return true
		var route := route_to(goal,adjacent)
		if route.is_empty():
			expect(false,"No viable route to "+str(goal))
			return false
		var next := route.front() as Vector2i
		if game.run.action_at(next)=="door":
			await tile(next)
			expect(game.run.action_at(next)=="shut","A tap opens the closed door")
			if game.run.level==0 and next==Vector2i(3,10):
				expect(game.run.nearby()==next,"The explicit action can target the open door")
				await tap(game.ENTER)
				expect(game.run.action_at(next)=="door","The action button can still shut the door")
				await tile(next)
		if not game.run.action_at(next).is_empty() and game.run.action_at(next)!="shut":
			await tap(game._pad_point(next-game.run.player))
		else:
			await tile(next)
		if game.run.player!=next:
			expect(false,"The tile cannot be crossed by touch: "+str(next))
			return false
	expect(false,"Too many steps toward "+str(goal))
	return false

func reach(marker: String) -> bool:
	var goal: Vector2i = game.run.marker(marker)
	if not await travel(goal,true):
		return false
	if game.run.nearby()==goal:
		await tap(game.ENTER)
	else:
		await tile(goal)
	return true

func exercise() -> void:
	root.size = Vector2i(320,568) if OS.get_cmdline_user_args().has("small") else Vector2i(390,844)
	game = APP.instantiate()
	game.quiet = true
	game.score.enabled = false
	root.add_child(game)
	await frames(3)
	if await travel(Vector2i(2,10),false) and await travel(Vector2i(3,10),false) and await reach("K"):
		expect(game.run.has_key and game.run.level==0,"The physical key can be picked up from the laundry")
		if await travel(Vector2i(5,15),false) and await reach("D"):
			expect(game.run.level==1,"The stairs move the player to the lobby")
			if await reach("P"):
				expect(game.run.power,"The live power box unlocks the street shutter")
				if await reach("E"):
					expect(game.run.end_state=="escaped","A full touchscreen playthrough escapes the hotel")
	if game.run.end_state=="escaped":
		expect(not game.run.has_ledger and game._escape_caption()=="La calle está en silencio.","The uncollected register leaves the plain ending intact")
		expect(game.score.cue=="report","The escape has a distinct ending score")
		game.quiet = false
		game.score.enabled = true
		game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		expect(game.score.cue=="report","Backgrounding on the ending cannot bring back the chase soundtrack")
		await tap(Vector2(195,485))
		expect(game.run.level==0 and game.run.end_state.is_empty() and not game.run.has_key,"The result button starts over without old progress")
	game.queue_free()
	await frames(2)
	print("Hotel campaign through touch input: ", "PASS" if failures==0 else "FAIL (%d)" % failures)
	quit(failures)
