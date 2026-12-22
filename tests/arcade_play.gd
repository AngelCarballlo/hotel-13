extends SceneTree
# Compact default arcade entry, one pointer, completed run and retry.
# Run with isolated XDG_DATA_HOME: a genuine record is written and read.

const DT := 1.0 / 30.0
const SPAN := Vector2(70.0, -28.0)
var issues: PackedStringArray = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		issues.append(message)


func _touch(at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 1
	event.position = at
	event.pressed = down
	root.push_input(event, true)


func _drag(at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = 1
	event.position = at
	root.push_input(event, true)


func _tap(button: Button) -> void:
	var point := button.get_global_transform_with_canvas() * (button.size * 0.5)
	_touch(point, true)
	_touch(point, false)


func _run() -> void:
	root.size = Vector2i(1050, 600)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.set_physics_process(false)
	await process_frame
	await process_frame
	var rider = game.rider
	var race = game.arcade_run
	if race == null or Engine.physics_ticks_per_second != 30:
		printerr("FAIL: run arcade play with -- --compact and default arcade")
		quit(1)
		return
	rider.haptics_enabled = false
	var start: float = game.sim_time
	var heading: Vector3 = rider.heading
	var touch_origin := root.get_visible_rect().size * 0.54
	var began_air := -1.0
	var flight := -1.0
	var first_clean := false
	var visible := 0
	var frames := 0
	var accepted := true
	_check(rider.state == &"surf" and rider.velocity.length() > 5.0, "starts directly surfing")
	for frame in range(1950):
		if frame == 7:
			_check(not race.started and race.score == 0, "idle does not start clock or score")
			_touch(touch_origin, true)
			_drag(touch_origin + SPAN)
		elif frame == 22:
			_touch(touch_origin + SPAN, false)
			_check(rad_to_deg(heading.angle_to(rider.heading)) > 8.0, "first drag carves")
		elif frame == 28:
			_touch(touch_origin, true)
		elif frame == 48:
			_touch(touch_origin, false)
		elif frame == 90:
			var before: float = race.remaining
			_tap(game.pause_menu.pause_button)
			await process_frame
			_check(paused and is_equal_approx(before, race.remaining), "touch pause freezes timer")
			_tap(game.pause_menu.find_child("Resume", true, false))
			_check(not paused, "resume is touch usable")
			_touch(touch_origin, true)
		elif frame > 90:
			var lap := (frame - 90) % 180
			var turn := Vector2(55.0 if int((frame - 90) / 180.0) % 2 == 0 else -55.0, -45.0)
			if lap == 0: _touch(touch_origin, true)
			elif lap == 2: _drag(touch_origin + turn)
			elif lap == 17: _touch(touch_origin + turn, false)
			elif lap == 108: _touch(touch_origin, true)
			elif lap == 128: _touch(touch_origin, false)
		if paused or race.finished:
			break
		accepted = game.step_simulation(DT, true)
		if not accepted:
			break
		frames += 1
		var point: Vector3 = rider.global_position + Vector3.UP * .8
		if not game.chase.is_position_behind(point) and root.get_visible_rect().has_point(game.chase.unproject_position(point)):
			visible += 1
		if began_air < 0.0 and not rider.last_takeoff.is_empty():
			began_air = float(rider.last_takeoff.time)
		if began_air >= 0.0 and flight < 0.0 and rider.state != &"air":
			flight = float(rider.last_landing.get("time", 0.0)) - began_air
			first_clean = rider.last_landing.get("clean", false)
		if frame % 60 == 0:
			await process_frame
	var duration: float = game.sim_time - start
	_check(accepted, "simulation accepts every step")
	_check(flight > 0.25 and first_clean, "aimless hold-release flies and lands cleanly")
	_check(visible > frames * 0.92, "camera holds rider in view")
	_check(race.finished and duration >= 60.0 and duration <= 65.0, "run ends after its play time")
	_check(race.score > 0 and race.waves > 0 and race.best >= race.score, "ride scores and tracks best")
	var earned: int = race.score
	var waves: int = race.waves
	var best: int = race.best
	if race.finished and race.retry_button.is_visible_in_tree():
		await process_frame
		var id: int = game.get_instance_id()
		_tap(race.retry_button)
		await process_frame
		await process_frame
		var next = current_scene
		_check(is_instance_valid(next) and next.get_instance_id() != id, "touch retries from results")
		if is_instance_valid(next) and next.get_instance_id() != id:
			game = next
			_check(game.rider.state == &"surf" and not game.arcade_run.started and game.arcade_run.best == best, "retry starts surfing and keeps record")
	else:
		issues.append("results do not expose retry")
	paused = false
	if is_instance_valid(game):
		game.set_physics_process(false)
		game.sound.set_muted(true)
		await create_timer(.14).timeout
		game.queue_free()
		await process_frame
	if issues.is_empty():
		print("ARCADE PLAY %.2fs first air %.2fs, %d waves, %d points, camera %d/%d, retry OK" % [duration, flight, waves, earned, visible, frames])
	else:
		for issue in issues: printerr("FAIL: ", issue)
	quit(0 if issues.is_empty() else 1)
