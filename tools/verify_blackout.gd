extends SceneTree
# Real pointer input and portrait frames; does not inject outcomes through the model.

var game: Node
var failures := 0
var folder := ""

func _initialize() -> void:
	call_deferred("_run")

func require_(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",detail)

func click(key: String) -> void:
	var target := game.get_node_or_null(key) as Button
	require_(target != null and not target.disabled, "clickable control: " + key)
	if not target or target.disabled:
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
	require_(node != null,"label: " + key)
	return node.text if node else ""

func capture(name_: String) -> void:
	if folder.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var rendered := root.get_texture().get_image()
	require_(rendered != null and rendered.save_png(folder.path_join(name_))==OK,"actual portrait capture: " + name_)

func choose(action: String) -> void:
	await click(action)
	await click("BlackoutNext")

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and args[0].is_absolute_path():
		folder = args[0]
		DirAccess.make_dir_recursive_absolute(folder)
	game = (load("res://game/main.tscn") as PackedScene).instantiate()
	game.save_path = "user://hotel13-blackout-proof.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	root.add_child(game)
	await process_frame
	await capture("01-blackout-title.png")
	await click("BlackoutStart")
	require_(label("BlackoutGoal")=="Saca a cuatro con vida","actual primary offer explains goal")
	await click("BlackoutBegin")
	await choose("Rescue")
	await choose("Seal")
	require_((game.get_node("VerifyVoice") as Button).text=="Intercom · 2","case three first darkness")
	await click("VerifyVoice")
	require_("reconoció" in label("RescueEvidence"),"intercom prints proof without sound")
	await capture("02-blackout-voice.png")
	await click("Pause")
	await click("Resume")
	require_("reconoció" in label("RescueEvidence"),"pause preserves probe, witness and local budget")
	await choose("Rescue")
	await choose("Rescue")
	await click("VerifyVoice")
	require_("desconectado" in label("RescueEvidence"),"a second call tells the opposite")
	await choose("Seal")
	await choose("Seal")
	require_((game.get_node("VerifyVoice") as Button).disabled,"no third call")
	await choose("Stairs")
	await choose("Rescue")
	require_(label("BlackoutEnding")=="Salieron todos" and label("BlackoutResult")=="5 a salvo  /  0 brechas","resource route earned clean ending")
	await capture("03-blackout-ending.png")
	await click("BlackoutAgain")
	await choose("Rescue")
	await choose("Rescue")
	require_(label("Breaches")=="Brechas 1/2","physical breach persists across cases")
	await choose("Rescue")
	await choose("Rescue")
	await choose("Rescue")
	require_(label("BlackoutEnding")=="Cayó el vestíbulo","second intrusion loses before full count")
	await capture("04-blackout-breach.png")
	require_(not FileAccess.file_exists(game.save_path),"Apagón did not rewrite classic records")
	game.music.silence_now()
	game.queue_free()
	await create_timer(.20).timeout
	if not failures:
		print("PASS: real pointer click perfect rescue and early lockdown failure, scarce calls, stairs, pause, original records")
	quit(0 if failures==0 else 1)
