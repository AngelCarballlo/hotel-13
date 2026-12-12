extends SceneTree

const APP = preload("res://escape/main.tscn")
var failed := 0

func _initialize() -> void:
	exercise.call_deferred()

func expect(ok: bool, detail: String) -> void:
	if not ok:
		failed += 1
		printerr("FAIL: ",detail)

func frames(count: int) -> void:
	for i in range(count):
		await process_frame

func press(at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = at
	event.pressed = down
	root.push_input(event,true)

func exercise() -> void:
	root.size = Vector2i(390,844)
	var game = APP.instantiate()
	game.quiet = true
	game.score.enabled = false
	root.add_child(game)
	await frames(3)
	var right := Vector2(157,749)
	press(right,true)
	await frames(5)
	var before: Vector2i = game.run.player
	var clock: float = game.run.enemy_clock
	game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	game.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	press(right,false)
	game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await frames(12)
	expect(game.run.enemy_clock==clock,"Foreground notification alone cannot restart a chase")
	game.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	press(right,true)
	press(right,false)
	await frames(10)
	expect(game.run.player==before and game.run.enemy_clock==clock,"While app focus is missing, neither taps nor the chase resume")
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await frames(3)
	expect(game.run.enemy_clock<clock and game.run.player==before,"Final focus restores time without repeating a held direction")
	press(right,true)
	press(right,false)
	expect(game.run.player==before+Vector2i.RIGHT,"A fresh tap works immediately after restoring focus")
	game.queue_free()
	await frames(2)
	print("Hotel background touch: ", "PASS" if failed==0 else "FAIL (%d)"%failed)
	quit(failed)
