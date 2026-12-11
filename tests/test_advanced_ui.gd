extends SceneTree

var failures := 0

func check(passed: bool, message: String) -> void:
	if not passed:
		failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	call_deferred("_run")

func press(game: Node, key: String) -> bool:
	var button := game.get_node_or_null(key) as Button
	check(button != null, "control exists: " + key)
	if not button:
		return false
	button.pressed.emit()
	return true

func _run() -> void:
	var game := (load("res://game/main.tscn") as PackedScene).instantiate()
	game.save_path = "user://hotel13-advanced-test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	root.add_child(game)
	await process_frame
	press(game,"Start")
	press(game,"Deny")
	var feedback := game.get_node_or_null("Verdict") as Label
	check(feedback and feedback.text.begins_with("Debías abrir."), "denying a valid guest yields an actionable correction")
	press(game,"Next")
	press(game,"Admit")
	feedback = game.get_node_or_null("Verdict") as Label
	check(feedback and feedback.text.begins_with("Debías denegar."), "admitting an invalid guest yields an actionable correction")
	press(game,"Pause")
	press(game,"Exit")
	if not press(game,"Shift1"):
		quit(1)
		return
	check(game.has_node("ProtocolBrief"), "new protocol shown before first case")
	press(game,"BeginShift")
	var room := game.get_node_or_null("Room") as Label
	check(room and room.text == "06", "reservation retains original room")
	press(game,"Ledger")
	var amendment := game.get_node_or_null("LedgerTransfer") as Label
	check(amendment and "09" in amendment.text and "Firma:" in amendment.text, "separate signed transfer shows destination")
	press(game,"Close")
	for a in ["Admit","Admit","Deny","Deny","Admit","Deny","Deny","Admit"]:
		press(game,a)
		press(game,"Next")
	var score := game.get_node_or_null("FinalScore") as Label
	check(score and score.text == "8 / 8", "actual UI signed-transfer shift mastered")
	check(game.record.slots[1].best == 8, "timed mastery recorded separately")
	press(game,"Review")
	check(game.has_node("CaseVerdict"), "review offers decision-linked rationale")
	press(game,"BackReport")
	press(game,"Reception")
	press(game,"Practice")
	press(game,"Shift2")
	press(game,"BeginShift")
	var clock := game.get_node_or_null("Clock") as Label
	check(clock and clock.text == "Sin reloj", "practice removes timer")
	var old_marks: Array = game.record.slots.duplicate(true)
	check(not game.has_node("Practice"), "mode cannot change in the middle of a shift")
	game._process(121.0)
	check(game.has_node("Admit"), "untimed practice cannot expire")
	press(game,"Pause")
	game._process(121.0)
	press(game,"Resume")
	for i in range(8):
		if i == 1:
			press(game,"Ledger")
			var rotation := game.get_node_or_null("LedgerRotation") as Label
			check(rotation and "00:00" in rotation.text and "3 golpes" in rotation.text, "actual ledger uses timestamp and revision")
			press(game,"Close")
		press(game,["Admit","Admit","Deny","Deny","Admit","Admit","Deny","Deny"][i])
		press(game,"Next")
	score = game.get_node_or_null("FinalScore") as Label
	check(score and score.text == "8 / 8", "actual UI midnight shift mastered")
	check(game.record.slots == old_marks, "practice did not write any timed slot")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	if failures == 0:
		print("PASS: real controls, signed transfers, midnight changes, review and untimed practice")
	quit(1 if failures else 0)
