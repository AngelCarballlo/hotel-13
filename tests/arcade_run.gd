extends SceneTree
## The straight-through arcade run: no start or score from drifting; distinct
## moves bank once, deadline lets a tube finish, pause owns touch and retry.

const RUN := preload("res://ui/arcade_run.gd")
const PAUSE := preload("res://ui/pause_menu.gd")
const PATH := "user://arcade-run-test.cfg"
const DT := 1.0 / 60.0

class Rider extends RefCounted:
	var arcade_input_active := false
	var state: StringName = &"surf"
	var wave_energy := 0.6
	var physical_planing := 0.9
	var tube_amount := 0.0
	var lean := 0.0
	var velocity := Vector3(6, 0, 0)
	var position := Vector3.ZERO
	var last_takeoff: Dictionary = {}
	var last_landing: Dictionary = {}

var failures := 0
var retries := 0
var modes := 0
var samples := 0
var packet := 3


func _initialize() -> void:
	call_deferred("_test")


func _require(assertion: bool, label: String) -> void:
	if not assertion:
		printerr("ARCADE FAIL: ", label)
		failures += 1


func _ticks(run: RUN, rider: Rider, n: int) -> void:
	for i in n:
		run.advance(DT, rider)


func _test() -> void:
	DirAccess.remove_absolute(PATH)
	var menu := PAUSE.new("user://arcade-run-test-settings.cfg")
	root.add_child(menu)
	var run := RUN.new(PATH)
	menu.mount_arcade(run)
	run.retry_requested.connect(func(): retries += 1)
	menu.mode_requested.connect(func(on: bool): modes += -10 if on else 1)
	run.wave_at = func(_p: Vector3) -> int:
		samples += 1
		return packet
	var rider := Rider.new()
	_ticks(run, rider, 120)
	_require(!run.started and run.remaining == RUN.RUN_SECONDS and run.score == 0 and samples == 0, "passive surf is idle")
	rider.arcade_input_active = true
	rider.lean = 0.4
	_ticks(run, rider, 80)
	_require(run.started and run.waves == 1 and run.score == 230 and samples < 8, "one wave + one sustained turn; packet sample budget")
	_ticks(run, rider, 80)
	_require(run.score == 230, "cannot farm same packet and same turn")

	# Tiny, clean hops are still not tricks.
	rider.state = &"air"
	rider.last_takeoff = {"time": 3.0, "position": Vector3.ZERO}
	rider.position.y = 0.3
	_ticks(run, rider, 12)
	rider.state = &"surf"
	rider.last_landing = {"time": 3.2, "clean": true}
	_ticks(run, rider, 1)
	_require(run.score == 230, "tiny hop has no reward")

	# A genuine airborne maneuver banks once, on landing.
	rider.state = &"air"
	rider.last_takeoff = {"time": 4.0, "position": Vector3.ZERO}
	rider.position.y = 1.5
	_ticks(run, rider, 60)
	_require(run.score == 230, "no points before a clean landing")
	rider.state = &"surf"
	rider.last_landing = {"time": 5.0, "clean": true}
	rider.position.y = 0.0
	_ticks(run, rider, 1)
	_require(run.score == 664, "clean air scores with chain")

	# A failed tube throws away the unbanked reward.
	rider.tube_amount = 0.8
	_ticks(run, rider, 60)
	rider.state = &"wipeout"
	_ticks(run, rider, 1)
	_require(run.score == 664, "failed tube has no reward")

	# A new wave is distinct, and doesn't lose its tube at the deadline.
	rider.state = &"surf"
	rider.tube_amount = 0.0
	rider.lean = 0.0
	packet = 4
	_ticks(run, rider, 30)
	_require(run.waves == 2 and run.score == 804, "second packet scores independently; wipeout clears chain")
	rider.tube_amount = 0.8
	run.remaining = 0.2
	_ticks(run, rider, 45)
	_require(!run.finished and run.remaining < 0.0, "deadline doesn't cut active tube")
	rider.tube_amount = 0.0
	_ticks(run, rider, 1)
	_require(run.finished and run.score >= 1066 and run.score <= 1067 and run.best == run.score, "tube completion ends run and banks personal best")

	await process_frame
	var retry := run.retry_button
	var touch := InputEventScreenTouch.new()
	touch.index = 3
	touch.position = retry.get_global_transform_with_canvas() * (retry.size * 0.5)
	touch.pressed = true
	menu._input(touch)
	touch.pressed = false
	menu._input(touch)
	_require(retries == 1, "retry touch routes once")
	menu.set_paused(true)
	_require(paused and !run.visible and menu.stats_label.text == run.summary(), "pause hides arcade HUD and shows record")
	await process_frame
	var mode: Button = menu._mode_button
	touch.position = mode.get_global_transform_with_canvas() * (mode.size * 0.5)
	touch.pressed = true
	menu._input(touch)
	touch.pressed = false
	menu._input(touch)
	_require(modes == 1 and !paused, "native touch swaps to free surf")

	var again := RUN.new(PATH)
	root.add_child(again)
	_require(again.best == run.best and again.remaining == RUN.RUN_SECONDS and !again.started and again.score == 0, "new run keeps only personal best")
	print("ARCADE RUN score=%d reload=%d failures=%d" % [run.score, again.best, failures])
	DirAccess.remove_absolute(PATH)
	quit(1 if failures else 0)
