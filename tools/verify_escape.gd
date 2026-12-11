extends SceneTree
# Actual entry point and real touchscreen viewport events; no game-state injection.

var game
var out := ""
var failed := false
var hero := false
var tracking_hero := false

func _initialize() -> void:
	call_deferred("_run")

func require_(ok: bool,detail: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: ",detail," at ",game.run.player," / ",game.run.enemy," floor ",game.run.level)

func capture(name_: String) -> void:
	if out.is_empty() or DisplayServer.get_name()=="headless":
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var rendered := root.get_texture().get_image()
	require_(rendered != null and rendered.save_png(out.path_join(name_))==OK,"capture " + name_)

func touch(at: Vector2,index := 0) -> void:
	for down in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index = index
		event.position = at
		event.pressed = down
		root.push_input(event,true)
		await process_frame

func tile(at: Vector2i) -> void:
	await touch(game._at(Vector2(at)))
	for i in range(260):
		await process_frame
		if tracking_hero and not hero and game.run.end_state.is_empty() and game.run.visible_watch and game.run.dist(game.run.player,game.run.enemy)<=4:
			hero = true
			await capture("06-hero.png")
		if not game.run.end_state.is_empty() or (game.route.is_empty() and game.requested==game.run.NONE):
			break

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0].is_absolute_path():
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	var path := str(ProjectSettings.get_setting("application/run/main_scene"))
	require_(path=="res://escape/main.tscn","new top-down game is the project entry point")
	game = (load(path) as PackedScene).instantiate()
	game.quiet = true
	game.score.enabled = false
	root.add_child(game)
	await process_frame
	await capture("01-lavanderia.png")
	await tile(game.run.markers("B")[1])
	require_(game.run.spent_bells.size()==1,"physical bell activates through touch and approach")
	await tile(game.run.marker("K"))
	require_(game.run.has_key and game.run.end_state.is_empty(),"key retrieved without getting caught")
	await tile(game.run.goal())
	require_(game.run.level==1,"locked stairs lead to second floor")
	await capture("02-vestibulo.png")
	await tile(game.run.marker("P"))
	require_(game.run.power and game.run.end_state.is_empty(),"fuse box trips shutter")
	await capture("03-corriente.png")
	await tile(game.run.markers("B")[0])
	require_(game.run.spent_bells.size()==1,"upper bell distracts from the exit route")
	await tile(game.run.markers("+")[0])
	require_(game.run.doors.has(game.run.markers("+")[0]),"player opens upstairs shortcut")
	await tile(game.run.goal())
	require_(game.run.end_state=="escaped","street exit reached by taps")
	await capture("04-escape.png")
	if failed:
		quit(1)
		return
	await touch(Vector2(195,485))
	require_(game.run.level==0 and game.run.end_state.is_empty(),"retry returns to laundry")
	tracking_hero = true
	for i in range(5):
		await tile(game.run.enemy)
		if game.run.end_state=="caught":
			break
	require_(game.run.end_state=="caught","walking directly into bellhop loses")
	await capture("05-peligro.png")
	await touch(Vector2(195,485))
	require_(game.run.level==0 and game.run.end_state.is_empty(),"restart after loss is immediately playable")
	# A held virtual joystick moves continuously; release outside it must stop.
	var begin: Vector2i = game.run.player
	var drag := InputEventScreenTouch.new()
	drag.index = 4
	drag.position = Vector2(59,732)
	drag.pressed = true
	root.push_input(drag,true)
	for i in range(7):
		await process_frame
	require_(game.run.player.x<begin.x,"held touch joystick physically moves left")
	drag.position = Vector2(179,670)
	drag.pressed = false
	root.push_input(drag,true)
	await process_frame
	var stopped: Vector2i = game.run.player
	for i in range(9):
		await process_frame
	require_(game.run.player==stopped and game.touch_id==-2,"releasing outside the joystick clears input")
	game.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	var now: Vector2i = game.run.player
	await process_frame
	require_(game.world_dim and game.run.player==now,"focus loss freezes threat and clears physical input")
	game.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	require_(not game.world_dim,"focus return resumes scene")
	if not failed:
		print("PASS: actual project entry, touch-driven bell and key, two floors, power, escape, capture, retry, joystick release and focus pause")
	quit(1 if failed else 0)
