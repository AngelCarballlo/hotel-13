extends SceneTree
# Play through the graphical viewport with an actual audio-mixing driver.

var game: Node
var tap := AudioEffectCapture.new()
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func click(key: String) -> void:
	var target := game.get_node_or_null(key) as Button
	check(target != null,"viewport control exists: " + key)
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

func sample(seconds: float) -> Dictionary:
	tap.clear_buffer()
	await create_timer(seconds).timeout
	var samples := tap.get_buffer(tap.get_frames_available())
	var power := 0.0
	var peak := 0.0
	for frame in samples:
		power += frame.length_squared()*.5
		peak = maxf(peak,maxf(absf(frame.x),absf(frame.y)))
	return {"frames":samples.size(),"rms":sqrt(power/maxi(1,samples.size())),"peak":peak}

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("Requires a real Godot display and audio mixer")
		quit(1)
		return
	tap.buffer_length = 1.0
	AudioServer.add_bus_effect(0,tap)
	game = (load("res://game/main.tscn") as PackedScene).instantiate()
	game.save_path = "user://hotel13-score-proof.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	root.add_child(game)
	await create_timer(1.0).timeout
	var lobby := await sample(.32)
	check(lobby.frames > 4000 and lobby.rms > .009,"lobby audio reaches Master mix: %s" % lobby)
	await click("Start")
	await create_timer(.30).timeout
	var music: Node = game.get_node("Score")
	check(music.level.lobby > .10 and music.level.desk > .10,"lobby and shift overlap during the crossfade")
	await create_timer(.63).timeout
	var desk := await sample(.23)
	check(music.cue == "desk" and not music.channel.lobby.playing and desk.rms > .007,"active shift reaches mix and old decoder is stopped: %s" % desk)
	await click("Knocks")
	var knocks := await sample(.23)
	check(game.audio_player.playing and music.duck_gain <= .40 and knocks.peak > .16,"knocks are audible above ducked music: %s" % knocks)
	game.remaining = 25.0
	await create_timer(.25).timeout
	check(music.cue == "midnight" and music.level.desk > .15,"deadline crossfades away from the desk")
	await click("Pause")
	await create_timer(.98).timeout
	var silent := await sample(.22)
	check(silent.rms < .00025,"pause fades to silence: %s" % silent)
	await click("Exit")
	await click("Settings")
	await click("Sound")
	await create_timer(.15).timeout
	silent = await sample(.22)
	check(silent.rms < .00025,"mute also silences new cue: %s" % silent)
	await click("Sound")
	await create_timer(.95).timeout
	lobby = await sample(.30)
	check(lobby.rms > .008,"unmute returns audible music: %s" % lobby)
	music.silence_now()
	game.queue_free()
	await create_timer(.20).timeout
	AudioServer.remove_bus_effect(0,0)
	if failures == 0:
		print("PASS: live GUI/pointer, Master audio samples, crossfade, audible knocks, ducking, pause and mute")
		print("Measured lobby RMS %.4f, desk RMS %.4f, knock peak %.4f and mute RMS %.6f" % [lobby.rms,desk.rms,knocks.peak,silent.rms])
	quit(1 if failures else 0)
