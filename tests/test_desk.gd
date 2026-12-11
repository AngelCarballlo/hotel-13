extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	call_deferred("_run")

func press(game: Node, key: String) -> void:
	var button := game.get_node_or_null(key) as Button
	check(button != null, "button is accessible: " + key)
	if button:
		button.pressed.emit()

func _run() -> void:
	var game := (load("res://game/main.tscn") as PackedScene).instantiate()
	game.save_path = "user://hotel13-desk-test.json"
	root.add_child(game)
	await process_frame
	press(game,"Shift1")
	press(game,"BeginShift")
	var cab := game.get_node_or_null("GuestTop") as Label
	var acknowledge := game.get_node_or_null("Admit") as Button
	var clock := game.get_node_or_null("Clock") as Label
	press(game,"Inspect")
	check(game.get_node_or_null("Evidence") != null, "mirror provides accessible evidence")
	var mirror := game.get_node_or_null("Inspect") as Button
	if mirror:
		mirror.set_pressed_no_signal(false)
		press(game,"Inspect")
		check(mirror.button_pressed, "a repeated tap cannot clear the active evidence tab")
	check(game.get_node_or_null("GuestTop") == cab and game.get_node_or_null("Clock") == clock, "mirror keeps the cab and clock anchors")
	check(game.get_node_or_null("Admit") == acknowledge, "no forced return to the reservation before deciding")
	press(game,"Ledger")
	check(game.get_node_or_null("LedgerTransfer") != null, "mirror goes straight to signed ledger")
	check(game.get_node_or_null("Evidence") == null, "one sheet is visible; no hidden evidence can steal focus")
	press(game,"Pause")
	press(game,"Resume")
	check(game.get_node_or_null("LedgerTransfer") != null, "resume restores the evidence tab")
	press(game,"Admit")
	check(game.shift.score == 1 and game.shift.results.size() == 1, "signed transfer can be accepted while looking at its ledger")
	check(game.get_node_or_null("Deny") == null, "case cannot be double-submitted")
	press(game,"Next")
	check(game.get_node_or_null("Room") != null and game.get_node_or_null("LedgerTransfer") == null, "next case always resets to its own reservation")
	press(game,"Inspect")
	press(game,"Close")
	check(game.get_node_or_null("Room") != null, "one tap returns to reservation")
	if not failures:
		print("PASS: fixed cab and clock, one-touch evidence comparison, verdicts from evidence, pause and fresh guest")
	quit(1 if failures else 0)
