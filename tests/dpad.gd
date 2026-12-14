extends SceneTree

var game
var failures := 0

func _initialize() -> void:
	call_deferred("_test")

func check(result: bool, label: String) -> void:
	if not result:
		failures += 1
		printerr("FAIL: ",label)

func finger(at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = at
	event.pressed = down
	root.push_input(event,true)

func key(code: Key, echo_ := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	event.echo = echo_
	root.push_input(event,true)

func _test() -> void:
	root.size = Vector2i(390,844)
	game = (load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene).instantiate()
	game.quiet = true
	game.score.enabled = false
	root.add_child(game)
	await process_frame
	var start: Vector2i = game.run.player
	# Godot's Web input can report an emulated mouse press before its touch.
	var synthetic := InputEventMouseButton.new()
	synthetic.device = InputEvent.DEVICE_ID_EMULATION
	synthetic.button_index = MOUSE_BUTTON_LEFT
	synthetic.position = Vector2(157,749)
	synthetic.pressed = true
	root.push_input(synthetic,true)
	check(game.run.player==start,"a compatibility mouse event is not a second physical press")
	finger(Vector2(157,749),true)
	check(game.run.player==start+Vector2i.RIGHT,"the right arrow moves exactly one tile on press")
	await create_timer(.48).timeout
	check(game.run.player==start+Vector2i.RIGHT,"holding the same finger never repeats")
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = Vector2(103,695)
	root.push_input(drag,true)
	finger(Vector2(103,695),false)
	check(game.run.player==start+Vector2i.RIGHT,"sliding or releasing over another arrow never moves")
	finger(Vector2(157,749),true)
	finger(Vector2(157,749),false)
	check(game.run.player==start+Vector2i(2,0),"a second distinct tap moves one more cell")
	var far: Vector2 = game._at(Vector2(start+Vector2i(5,0)))
	finger(far,true)
	finger(far,false)
	await create_timer(.4).timeout
	check(game.run.player==start+Vector2i(2,0),"a remote map tap does not queue a route")
	key(KEY_LEFT)
	key(KEY_LEFT,true)
	check(game.run.player==start+Vector2i.RIGHT,"keyboard arrows are single-step; key echo is ignored")
	finger(Vector2(103,695),true)
	finger(Vector2(103,695),false)
	check(game.run.player==start+Vector2i(1,-1),"up moves one vertical tile")
	finger(Vector2(103,803),true)
	finger(Vector2(103,803),false)
	check(game.run.player==start+Vector2i.RIGHT,"down moves one vertical tile")
	finger(Vector2(49,749),true)
	finger(Vector2(49,749),false)
	check(game.run.player==start,"left returns to the starting tile")
	finger(game._at(Vector2(start+Vector2i.UP)),true)
	finger(game._at(Vector2(start+Vector2i.UP)),false)
	check(game.run.hiding(),"tapping an adjacent linen closet still enters it in one step")
	game.run.lose()
	await process_frame
	finger(Vector2(195,485),true)
	check(game.run.end_state.is_empty() and game.run.player==start,"a retry press restarts at the entrance")
	finger(Vector2(157,749),true)
	check(game.run.player==start,"a repeated press from the retry finger cannot advance the new run")
	finger(Vector2(157,749),false)
	finger(Vector2(157,749),true)
	finger(Vector2(157,749),false)
	check(game.run.player==start+Vector2i.RIGHT,"the next tap after releasing really moves")
	game.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	var paused: Vector2i = game.run.player
	finger(Vector2(157,749),true)
	finger(Vector2(157,749),false)
	check(game.run.player==paused,"focus loss blocks movement")
	game.queue_free()
	await process_frame

	# A compact touch must tolerate a thumb just outside the visible key,
	# without turning a diagonal between two arrows into a guessed move.
	root.size = Vector2i(320,568)
	game = (load(ProjectSettings.get_setting("application/run/main_scene")) as PackedScene).instantiate()
	game.quiet = true
	game.score.enabled = false
	root.add_child(game)
	await process_frame
	var origin: Vector2 = game._scene_offset()
	var ordinary: Vector2 = game._pad_point(Vector2i.RIGHT)
	var edge := origin+ordinary+Vector2(31,0)
	finger(edge,true)
	check(game.run.player==start+Vector2i.RIGHT,"the compact right key catches a thumb 31 logical pixels from its center")
	finger(edge,false)
	var above: Vector2 = game._pad_point(Vector2i.UP)
	var between := origin+(ordinary+above)*.5
	finger(between,true)
	finger(between,false)
	check(game.run.player==start+Vector2i.RIGHT,"an exact diagonal between arrows never guesses a direction")
	var nearer_up := between+Vector2(0,-3)
	finger(nearer_up,true)
	finger(nearer_up,false)
	check(game.run.player==start+Vector2i(1,-1),"an expanded overlapping corner chooses only the nearest key")
	game.queue_free()
	await process_frame
	if failures==0:
		print("PASS: one tap one tile, no hold/drag/keyboard repeat, adjacent map touch, focus")
	quit(0 if failures==0 else 1)
