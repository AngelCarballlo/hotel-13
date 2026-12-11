extends SceneTree
# Diagnostic capture entry point, not part of mobile main scene.
# godot --path . --script tools/capture.gd -- /absolute/output-path

const Main = preload("res://game/main.tscn")

var destination: String
var game: Node

func _initialize() -> void:
	call_deferred("_run")

func press(key: String) -> void:
	(game.get_node(key) as Button).pressed.emit()

func capture(file: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var rendered := root.get_texture().get_image()
	if rendered == null or rendered.is_empty() or rendered.save_png(destination.path_join(file)) != OK:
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
	game.save_path = "user://hotel13-capture.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	root.add_child(game)
	await capture("01-entrada.png")
	press("Start")
	await create_timer(.30).timeout
	press("Admit")
	press("Next")
	for n in range(10):
		await capture("motion-%02d.png" % n)
	await create_timer(.30).timeout
	await capture("02-reserva.png")
	press("Inspect")
	await capture("03-inspeccion.png")
	press("Close")
	press("Deny")
	press("Next")
	for answer in ["Deny","Admit","Deny","Deny","Deny","Admit"]:
		press(answer)
		press("Next")
	await capture("04-resultados.png")
	print("PASS: captured four actual game states and live door frames")
	quit(0)
