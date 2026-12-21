extends SceneTree
## godot --headless --path . -s res://tests/surf_gesture.gd

var failures: PackedStringArray = []
const SIZE := Vector2(1024, 600)
const HOME := Vector2(360, 340)

func check(ok: bool, label: String) -> void:
	if not ok:
		failures.append(label)
		push_error(label)

func _initialize() -> void:
	var script = load("res://rider/gesture.gd")
	if not script:
		quit(1)
		return
	var g = script.new()
	g.begin(1, HOME, SIZE)
	g.drag(1, HOME + Vector2(0, -100))
	g.advance(1.0, true)
	check(g.steering.y < -0.75, "An immediate drag steers continuously and is not a jump")
	check(g.charge == 0.0, "A long carve does not accidentally become a jump")
	check(g.release(1, HOME + Vector2(0, -100)).is_empty(), "Releasing a carve never jumps")
	g.begin(4, HOME, SIZE)
	g.advance(0.55, true)
	var half: float = g.charge
	check(half > 0.0 and half < 1.0, "Holding still gradually compresses")
	g.drag(4, HOME + Vector2(80, -60))
	g.advance(0.55, true)
	check(g.charge > half, "Jump direction can be chosen after charging")
	g.begin(9, HOME, SIZE)
	check(g.release(9, HOME).is_empty() and g.active(), "Other fingers cannot steal/release the active touch")
	var jump: Dictionary = g.release(4, HOME + Vector2(80, -60))
	check(jump.has("strength") and jump.get("direction", Vector2.ZERO).x > 0.5, "Intentional charged directional release emits a jump")
	check(g.release(4, HOME).is_empty() and not g.active(), "A release is consumed exactly once")
	g.begin(2, HOME, SIZE)
	g.advance(2, true)
	check(g.release(2, HOME + Vector2(2, 1)).is_empty(), "Lifting after a static press does not jump")
	g.begin(2, HOME, SIZE)
	g.advance(0.6, true)
	g.cancel()
	check(g.release(2, HOME + Vector2(0, -90)).is_empty() and g.charge == 0.0, "Interrupted gesture is cleared on cancellation")
	g.begin(2, HOME, SIZE)
	g.advance(1.6, false)
	g.drag(2, HOME + Vector2(50, -60))
	check(g.steering.length() > 0.5 and g.release(2, HOME).is_empty(), "On land a long stationary hold may still turn into locomotion, not a jump")
	if failures.is_empty(): print("PASS gesture: direction, intent separation, primary ownership, interruption, context")
	quit(failures.size())
