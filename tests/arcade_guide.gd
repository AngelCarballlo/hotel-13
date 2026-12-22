extends SceneTree
## Lost-wave guide: appears only after a calm spell off a wave, points where the
## camera must turn, and goes away on a wave, in the air, after a fall or at the end.

const RUN := preload("res://ui/arcade_run.gd")
const DT := 1.0 / 30.0

class Rider extends RefCounted:
	var arcade_input_active := true
	var state: StringName = &"surf"
	var wave_energy := 0.0
	var physical_planing := 0.9
	var tube_amount := 0.0
	var lean := 0.0
	var velocity := Vector3(6, 0, 0)
	var position := Vector3.ZERO
	var last_takeoff: Dictionary = {}
	var last_landing: Dictionary = {}

var failures: PackedStringArray = []
var target := Vector3(0, 0, -40)

func check(ok: bool, detail: String) -> void:
	if not ok: failures.append(detail)

func ticks(run: RUN, rider: Rider, seconds: float) -> void:
	for i in roundi(seconds / DT): run.advance(DT, rider)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var path := "user://arcade-guide-test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var game := RUN.new(path)
	root.add_child(game)
	game.guide_target = func(_p: Vector3) -> Vector3: return target
	game.view_forward = func() -> Vector3: return Vector3(0, 0, -1)
	var rider := Rider.new()

	rider.arcade_input_active = false
	ticks(game, rider, 6.0)
	check(not game.started and not game.guiding, "no guide before the run starts")

	rider.arcade_input_active = true
	rider.wave_energy = 0.6
	ticks(game, rider, 4.0)
	check(not game.guiding, "no guide while riding a wave")

	rider.wave_energy = 0.0
	ticks(game, rider, RUN.GUIDE_AFTER - 0.5)
	check(not game.guiding, "no guide before the grace period ends")
	ticks(game, rider, 1.0)
	check(game.guiding, "guide appears after losing the wave")
	check(absf(game._guide.angle) < 0.01, "target straight ahead points up (angle %f)" % game._guide.angle)
	check(game._guide_label.text == "Busca la ola", "far crest says to look for it")

	target = Vector3(40, 0, -40) # ahead and to the right
	ticks(game, rider, DT)
	check(game._guide.angle > 0.3 and game._guide.angle < PI * 0.5, "right of the camera is clockwise: %f" % game._guide.angle)
	target = Vector3(-40, 0, -40)
	ticks(game, rider, DT)
	check(game._guide.angle < -0.3, "left of the camera is anticlockwise: %f" % game._guide.angle)
	target = Vector3(0, 0, 40) # behind us
	ticks(game, rider, DT)
	check(absf(absf(game._guide.angle) - PI) < 0.05, "behind points down: %f" % game._guide.angle)
	target = Vector3(0, 0, -12)
	ticks(game, rider, DT)
	check(game._guide_label.text == "Ahí viene la ola", "near crest says it is coming")

	var turned := Vector3(1, 0, 0) # camera now looks right: the same target is on the left
	game.view_forward = func() -> Vector3: return turned
	target = Vector3(0, 0, -40)
	ticks(game, rider, DT)
	check(game._guide.angle < 0.0, "angle follows the camera, not the world: %f" % game._guide.angle)

	rider.state = &"air"
	ticks(game, rider, DT)
	check(not game.guiding, "a jump hides the guide")
	rider.state = &"surf"
	ticks(game, rider, 1.0)
	check(not game.guiding, "and restarts the grace period")
	ticks(game, rider, RUN.GUIDE_AFTER)
	check(game.guiding, "guide returns after another calm spell")
	rider.state = &"wipeout"
	ticks(game, rider, DT)
	check(not game.guiding, "a fall hides the guide")
	rider.state = &"surf"
	rider.wave_energy = 0.6
	ticks(game, rider, DT)
	check(not game.guiding, "catching a wave hides it")

	game.guide_target = Callable()
	rider.wave_energy = 0.0
	ticks(game, rider, 5.0)
	check(not game.guiding, "no target provider, no guide (free-surf safe)")

	game.guide_target = func(_p: Vector3) -> Vector3: return Vector3(0, 0, -40)
	game.remaining = 0.5
	ticks(game, rider, 1.0)
	check(not game.guiding, "no guide once time is up")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if failures.is_empty():
		print("arcade_guide: ok")
		quit(0)
	else:
		for f in failures: printerr("FAIL: ", f)
		quit(1)
