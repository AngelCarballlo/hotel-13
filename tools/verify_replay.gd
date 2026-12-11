extends SceneTree
# Automated handheld-size visual/UI proof. Decisions for the new deck use labels, not model rules.

var game: Node
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func require(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func click(key: String) -> void:
	var target := game.get_node_or_null(key) as Button
	require(target != null,"viewport control exists: " + key)
	if not target:
		return
	var position := target.get_global_rect().get_center()
	for down in [true,false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.position = position
		button.global_position = position
		button.pressed = down
		root.push_input(button,true)
		await process_frame

func label(key: String) -> String:
	var node := game.get_node_or_null(key) as Label
	require(node != null,"viewport label exists: " + key)
	return node.text if node else ""

func _verdict_from_papers() -> bool:
	var room := label("Room").to_int()
	var claim := label("GuestQuote").to_int()
	var heard := (game.get_node("Knocks") as Button).text.to_int()
	var expected := label("ExpectedKnocks").to_int()
	var midnight := label("ArrivalTime").begins_with("Llegó 00:")
	await click("Ledger")
	var transfer := label("LedgerTransfer")
	if "Firma:" in transfer:
		var copies := transfer.split(" a la ")
		if copies.size() == 2:
			room = copies[1].get_slice(".",0).to_int()
	if midnight:
		expected = label("LedgerRotation").get_slice(":",2).to_int()
	await click("Inspect")
	var mirror := label("Evidence")
	return room == claim and heard == expected and "ninguna figura" not in mirror and "mano alzada" not in mirror

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Requires an actual graphical viewport")
		quit(1)
		return
	game = (load("res://game/main.tscn") as PackedScene).instantiate()
	game.save_path = "user://hotel13-replay-proof.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	root.add_child(game)
	await process_frame
	await click("Shift2")
	await click("BeginShift")
	var fingerprint := []
	for response in [true,true,false,false,true,true,false,false]:
		fingerprint.append(label("GuestTop") + label("Room") + label("GuestQuote"))
		await click("Admit" if response else "Deny")
		await click("Next")
	require(label("FinalScore") == "8 / 8","initial authored route unchanged")
	await click("Replay")
	var repeated := []
	for i in range(8):
		repeated.append(label("GuestTop") + label("Room") + label("GuestQuote"))
		var approve := await _verdict_from_papers()
		await click("Admit" if approve else "Deny")
		await click("Next")
	require(repeated != fingerprint,"replay serves material new visible papers")
	require(label("FinalScore") == "8 / 8","midnight replay can be solved from the visible papers alone")
	game.music.silence_now()
	game.queue_free()
	await create_timer(.2).timeout
	if failures == 0:
		print("PASS: real viewport clicks; original and new Midnight earned 8/8; replay solved from visible papers, mirror and knock count")
	quit(1 if failures else 0)
