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
	# Nine logical pixels at 600px high should already respond gently. A tiny
	# change near centre should never go from zero to a hard carve.
	g.begin(6, HOME, SIZE)
	g.drag(6, HOME+Vector2.RIGHT*9.0)
	check(g.steering.x>.035 and g.steering.x<.18, "Small thumb motion begins steering progressively")
	g.drag(6,HOME+Vector2.RIGHT*28.0)
	check(g.steering.x>.68 and g.steering.x<.88,"An ordinary short drag gives useful control without moving halfway up the screen")
	g.drag(6,HOME+Vector2.RIGHT*5.0)
	g.drag(6,HOME+Vector2.RIGHT*7.0)
	check(g.steering.is_zero_approx(),"Recentering inside the dead zone suppresses small jitter without lifting")
	g.drag(6,HOME+Vector2.LEFT*28.0)
	check(g.steering.x<-.68,"One press can recenter and correct in the opposite direction")
	g.cancel()
	g.begin(7,HOME,SIZE)
	g.advance(1.0,false)
	g.advance(.018,true)
	var old_charge:float=g.charge
	var old_jump:Dictionary=g.release(7,HOME+Vector2.UP*80.0)
	check(old_charge==0.0 and old_jump.is_empty(),"Holding before the board is surfable cannot precharge a jump")
	g.begin(8,HOME,SIZE)
	g.advance(.70,true)
	check(g.release(8,HOME+Vector2.UP*14.0).is_empty(),"Small finger lift drift does not turn a charged hold into an ollie")
	g.begin(9,HOME,SIZE)
	g.advance(.35,true)
	g.drag(9,HOME+Vector2.UP*45.0)
	var delayed_carve:float=g.steering.y
	g.advance(.17,true)
	var delayed_release:Dictionary=g.release(9,HOME+Vector2.UP*45.0)
	check(delayed_carve<-.8 and delayed_release.is_empty(),"A late drag during initial compression is still a carve, even after a long hold")
	g.begin(10,HOME,SIZE)
	g.advance(.70,true)
	g.drag(10,HOME+Vector2.UP*65.0)
	g.drag(10,HOME)
	g.advance(.13,true)
	g.drag(10,HOME+Vector2.RIGHT*45.0)
	var corrected:float=g.steering.x
	check(corrected>.8 and g.release(10,HOME+Vector2.RIGHT*45.0).is_empty(),"A charged player can recenter deliberately, cancel the jump and steer without lifting")
	# A long swipe keeps the neutral point in reach. A circular sweep should
	# still aim radially, even when sampled as many small motion events.
	for size in [Vector2(360, 800), SIZE, Vector2(1920, 1080)]:
		g.begin(11, HOME, size)
		var reach: float = g.radius * 4.0
		for i in range(31):
			var arc := Vector2.UP.rotated(PI * i / 60.0)
			g.drag(11, HOME + arc * reach, true)
			check(g.steering.distance_to(arc) < .001, "Wide sweeps preserve direction")
		var center: Vector2 = g.origin
		g.drag(11, center - Vector2.RIGHT * g.radius, true)
		check(g.steering.x < -.99, "Countersteer within two radii without crossing the initial press")
		g.drag(11, center, true)
		g.advance(.15, true)
		check(not g.jump_armed(), "Crossing neutral briefly does not arm a jump")
		g.advance(.60, true)
		check(g.jump_armed(), "A deliberate return to neutral chains a carve into compression")
		var launch: Dictionary = g.release(11, center + Vector2.UP * g.radius)
		check(launch.get("direction") == Vector2.UP, "Jump uses the new centre")
	if failures.is_empty(): print("PASS gesture: direction, intent separation, primary ownership, interruption, context")
	quit(failures.size())
