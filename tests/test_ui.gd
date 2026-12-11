extends SceneTree

var failures := 0

func check(passed: bool, message: String) -> void:
	if not passed:
		failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	check(ResourceLoader.exists("res://game/main.tscn"), "game entry point exists")
	if failures:
		quit(1)
		return
	var packed := load("res://game/main.tscn") as PackedScene
	var game := packed.instantiate()
	game.save_path = "user://hotel13-ui-test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	root.add_child(game)
	await process_frame
	var start := game.get_node_or_null("Start") as Button
	check(start != null, "title presents start")
	if not start:
		quit(1)
		return
	start.pressed.emit()
	check(game.has_node("Admit") and game.has_node("Deny"), "first guest has real decisions")
	(game.get_node("Admit") as Button).pressed.emit()
	check(game.has_node("Next") and not game.has_node("Admit"), "feedback locks decision")
	(game.get_node("Next") as Button).pressed.emit()
	check(game.has_node("Inspect") and game.has_node("Knocks"), "physical and audio evidence can be opened")
	(game.get_node("Inspect") as Button).pressed.emit()
	check(game.has_node("Evidence") and game.has_node("Close"), "inspection has text evidence and a return action")
	(game.get_node("Close") as Button).pressed.emit()
	(game.get_node("Deny") as Button).pressed.emit()
	(game.get_node("Next") as Button).pressed.emit()
	(game.get_node("Pause") as Button).pressed.emit()
	check(game.has_node("Resume"), "pause exposes resume")
	(game.get_node("Resume") as Button).pressed.emit()
	for answer in ["Deny","Admit","Deny","Deny","Admit","Admit"]:
		(game.get_node(answer) as Button).pressed.emit()
		(game.get_node("Next") as Button).pressed.emit()
	check(game.has_node("Replay") and (game.get_node_or_null("FinalScore") as Label).text == "8 / 8", "full touch-button path ends with correct final score")
	if game.has_node("Replay"):
		(game.get_node("Replay") as Button).pressed.emit()
	check(game.has_node("Admit") and game.shift.index == 0 and not game.shift.replay_cases.is_empty(), "replay restarts at guest one with a new deck")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	if failures == 0:
		print("PASS: title, full shift, inspection, pause, report, replay")
	quit(1 if failures else 0)
