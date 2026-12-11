extends SceneTree
# Diagnostic capture entry point, not part of mobile main scene.
# godot --path . --script tools/capture.gd -- /absolute/output-path

const Main = preload("res://game/main.tscn")

var destination: String
var game: Node
var failure := false

func _initialize() -> void:
	call_deferred("_run")

func click(key: String) -> void:
	var target := game.get_node_or_null(key) as Button
	if not target or target.disabled:
		failure = true
		printerr("Capture cannot click ",key," in ",game.state)
		quit(1)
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

func capture(file: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var rendered := root.get_texture().get_image()
	if rendered == null or rendered.is_empty() or rendered.save_png(destination.path_join(file)) != OK:
		failure = true
		printerr("Capture failed: ", file)
		quit(1)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Capture requires a graphical Godot display driver.")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path():
		printerr("Usage: --script tools/capture.gd -- /absolute/output-path")
		quit(1)
		return
	destination = args[0]
	DirAccess.make_dir_recursive_absolute(destination)
	game = Main.instantiate()
	game.save_path = "user://hotel13-capture-v2.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	root.add_child(game)
	await capture("01-entrada.png")
	await click("Shift1")
	await click("BeginShift")
	for n in range(10):
		await capture("motion-%02d.png" % n)
	await create_timer(.30).timeout
	await capture("02-reserva.png")
	await click("Inspect")
	await capture("03-inspeccion.png")
	await click("Ledger")
	if not game.has_node("LedgerTransfer") or not game.has_node("Admit"):
		printerr("One-touch mirror to ledger failed")
		quit(1)
		return
	await click("Admit")
	await click("Next")
	for answer in ["Admit","Deny","Deny","Admit","Deny","Deny","Admit"]:
		await click(answer)
		await click("Next")
	if game.shift.score != 8:
		printerr("Relevo capture path was not scored 8/8")
		quit(1)
		return
	await click("Reception")
	await click("Shift2")
	await click("BeginShift")
	for answer in ["Admit","Admit","Deny","Deny"]:
		await create_timer(2.4).timeout
		await click(answer)
		await click("Next")
	await click("Ledger")
	await create_timer(.25).timeout
	await capture("03-parte.png")
	# Decide directly from the open midnight ledger; no trip back to the reservation.
	for answer in ["Deny","Admit","Deny","Deny"]:
		await create_timer(2.4).timeout
		await click(answer)
		await click("Next")
	if game.shift.score != 7:
		printerr("Medianoche capture path was not scored 7/8")
		quit(1)
		return
	await capture("04-resultados.png")
	print("PASS: sent viewport clicks, swapped evidence and ruled without closing it, completed Relevo and Medianoche, captured five actual game states and live door frames")
	quit(1 if failure else 0)
