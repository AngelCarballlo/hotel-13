extends SceneTree

const Run = preload("res://escape/escape_run.gd")
var failures := 0

func expect(active: bool, label: String) -> void:
	if not active:
		failures += 1
		printerr("FAIL: ", label)

func _initialize() -> void:
	var run := Run.new()
	run.enemy = Vector2i(9,4)
	run.player = Vector2i(10,5)
	expect(not run.knows_player(), "the initial position breaks line of sight")
	expect(run.walk(Vector2i.LEFT) and run.visible_watch, "the player's step into sight exposes the alert immediately")
	expect(run.walk(Vector2i.RIGHT) and not run.visible_watch, "one step out of sight clears the alert without clearing pursuit")
	expect(run.noise_time > 0, "breaking sight does not stop the enemy from hearing you")
	run.enemy = Vector2i(5,5)
	run.player = Vector2i(5,4)
	run.tick(.01)
	expect(run.visible_watch, "the guard sees the player at the mouth of the closet")
	expect(run.walk(Vector2i.LEFT) and run.hiding() and not run.visible_watch, "stepping into a closet clears the alert immediately")

	run = Run.new()
	run.started = true
	run.enemy = Vector2i(10,4)
	run.player = Vector2i(11,7)
	run.patrol_index = 1
	expect(not run.knows_player(), "the guard has not yet entered the player's aisle")
	run.tick(.46)
	expect(run.enemy == Vector2i(11,4) and run.visible_watch, "a patrol step into the aisle shows danger in the same update")
	if failures==0:
		print("PASS: sight enters and leaves synchronously; search survives loss of sight")
	quit(failures)
