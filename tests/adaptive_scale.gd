extends SceneTree
## Headless contract for the automatic render scale. No renderer needed.

const Adaptive := preload("res://ui/adaptive_scale.gd")

var failures: PackedStringArray = []

func check(condition: bool, detail: String) -> void:
	if not condition:
		failures.append(detail)

## Feeds `seconds` of frames at `frame` seconds each; returns how many changed the scale.
func feed(a: RefCounted, seconds: float, frame: float) -> int:
	var changes := 0
	var elapsed := 0.0
	while elapsed < seconds:
		if a.observe(frame): changes += 1
		elapsed += frame
	return changes

func _initialize() -> void:
	var a := Adaptive.new()
	a.set_frame_cap(60)
	check(is_equal_approx(a.scale, Adaptive.START_SCALE), "starts at the conservative scale")

	# A device holding 60 FPS stays put until the first probe, then steps up once.
	feed(a, Adaptive.MIN_COOLDOWN - 1.0, 1.0 / 60.0)
	check(is_equal_approx(a.scale, Adaptive.START_SCALE), "no change before the cooldown elapses")
	feed(a, 2.0, 1.0 / 60.0)
	check(a.scale > Adaptive.START_SCALE, "a calm spell probes one step up")

	# A slow device is driven down, never below the floor.
	var slow := Adaptive.new()
	slow.set_frame_cap(60)
	feed(slow, 60.0, 1.0 / 30.0)
	check(is_equal_approx(slow.scale, Adaptive.MIN_SCALE), "sustained 30 FPS against a 60 budget reaches the floor")
	feed(slow, 30.0, 1.0 / 30.0)
	check(slow.scale >= Adaptive.MIN_SCALE - 0.0001, "never goes below the floor")

	# A failed probe backs off: the next probe waits longer than the first.
	var probe := Adaptive.new()
	probe.set_frame_cap(60)
	probe.reset(0.8)
	feed(probe, Adaptive.MIN_COOLDOWN + 1.0, 1.0 / 60.0)
	var raised: float = probe.scale
	check(raised > 0.8, "probe raised the scale")
	feed(probe, 1.0, 1.0 / 30.0)
	check(probe.scale < raised, "slow window after a probe lowers it again")
	var after_fail: float = probe.scale
	feed(probe, Adaptive.MIN_COOLDOWN + 1.0, 1.0 / 60.0)
	check(is_equal_approx(probe.scale, after_fail), "cooldown doubled after the failed probe")
	feed(probe, Adaptive.MIN_COOLDOWN + 1.0, 1.0 / 60.0)
	check(probe.scale > after_fail, "probes again after the longer cooldown")

	# Hitches (pause, tab switch) are not load.
	var hitch := Adaptive.new()
	hitch.set_frame_cap(60)
	for i in 20:
		hitch.observe(2.0)
	check(is_equal_approx(hitch.scale, Adaptive.START_SCALE), "long frames are ignored")
	check(not hitch.observe(0.0) and not hitch.observe(-1.0), "non-positive deltas are ignored")

	# A 30 FPS cap measured at 30 FPS is healthy, not slow.
	var capped := Adaptive.new()
	capped.set_frame_cap(30)
	feed(capped, 4.0, 1.0 / 30.0)
	check(capped.scale >= Adaptive.START_SCALE, "frames at the cap budget do not lower the scale")

	# Clearly overloaded: two steps at once.
	var heavy := Adaptive.new()
	heavy.set_frame_cap(60)
	feed(heavy, 1.0, 1.0 / 20.0)
	check(is_equal_approx(heavy.scale, Adaptive.START_SCALE - 2.0 * Adaptive.STEP), "very slow window drops two steps")

	# The compact controller keeps a normal quality floor unless sustained
	# frame time is worse than 28 FPS, then permits the emergency range.
	var compact := Adaptive.new()
	compact.compact = true
	feed(compact, 10.0, 1.0 / 32.0)
	check(is_equal_approx(compact.scale, Adaptive.COMPACT_NORMAL_FLOOR), "moderately slow compact window preserves detail")
	feed(compact, 4.0, 1.0 / 22.0)
	check(is_equal_approx(compact.scale, Adaptive.MIN_SCALE), "truly overloaded compact device can fall further")
	feed(compact, 4.0, 1.0 / 32.0)
	check(is_equal_approx(compact.scale, Adaptive.MIN_SCALE), "a moderate but slow window does not increase resolution")

	if failures.is_empty():
		print("adaptive_scale: ok")
		quit(0)
	else:
		for f in failures: printerr("FAIL: ", f)
		quit(1)
