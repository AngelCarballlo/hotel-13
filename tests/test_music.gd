extends SceneTree

var attempts := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		attempts += 1
		printerr("FAIL: ",message)

func _initialize() -> void:
	call_deferred("_run")

func press(game: Node, button: String) -> void:
	var target := game.get_node_or_null(button) as Button
	check(target != null,"button exists: " + button)
	if target:
		target.pressed.emit()

func _run() -> void:
	var game := (load("res://game/main.tscn") as PackedScene).instantiate()
	game.save_path = "user://hotel13-music-test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	root.add_child(game)
	await process_frame
	var music: Node = game.get_node_or_null("Score")
	check(music != null,"after boot the title has a persistent score mixer")
	if not music:
		quit(1)
		return
	check(music.cue == "lobby","arrival begins in the lobby")
	press(game,"Start")
	check(music.cue == "desk","normal shift changes cue")
	game.remaining = 25.0
	game._process(.01)
	check(music.cue == "midnight","pressure triggers score but keeps the visible clock")
	check(game.get_node("Clock").text == "00:25","timer warning remains visible without audio")
	press(game,"Inspect")
	check(music.cue == "midnight","evidence does not restart the music")
	press(game,"Close")
	press(game,"Knocks")
	check(music.duck_remaining > .2,"diegetic knocks duck the music")
	check(game.get_node("Knocks").text == "Golpes: 2","knock reading is audio-independent")
	press(game,"Pause")
	check(music.cue == "" and not game.audio_player.playing,"pause silences music and cancels outstanding knocks")
	press(game,"Resume")
	check(music.cue == "midnight","resume returns to the appropriate cue")
	game._process(26.0)
	check(music.cue == "report","end of shift has a closing cue")
	press(game,"Reception")
	press(game,"Settings")
	press(game,"Sound")
	check(not music.enabled,"existing mute switch governs score")
	for p in music.get_children():
		check(not p.playing,"mute is immediate for all outgoing streams")
	press(game,"Sound")
	check(music.enabled and music.cue == "lobby","unmute restores the active lobby bed")
	press(game,"Back")
	press(game,"Practice")
	press(game,"Shift2")
	press(game,"BeginShift")
	check(music.cue == "midnight","advanced midnight practice gets its musical identity without the clock")
	check(game.get_node("Clock").text == "Sin reloj","soundtrack doesn't add a countdown to practice")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	if attempts == 0:
		print("PASS: score routing, visible cues, knock ducking, pause, report, mute and practice")
	quit(1 if attempts else 0)
