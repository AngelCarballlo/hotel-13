extends SceneTree
## Refactor safety net: a scripted ride (steering, a forced airborne spell, landing)
## must follow the same trajectory. Run with GOLDEN_RECORD=1 to print new samples.

const RIDER := preload("res://rider/surf_controller.gd")
const DT := 1.0 / 60.0
const STEPS := 700
const EVERY := 50
const TOLERANCE := 0.002

# [step, state, x, y, z, vx, vy, vz, planing]
const EXPECTED := [
	[0, &"surf", 0.09953, 0.05541, -29.99995, 5.98048, 0.02452, -0.00374, 0.74074],
	[50, &"surf", 4.73010, 0.18167, -30.03050, 5.18751, 0.18171, -0.05327, 0.44300],
	[100, &"surf", 8.79384, 0.06847, -30.07485, 4.58482, -0.34698, -0.05669, 0.22439],
	[150, &"surf", 12.37354, -0.08214, -30.13010, 4.03605, 0.00708, -0.07812, 0.07364],
	[200, &"surf", 15.54483, 0.02857, -30.20420, 3.59974, 0.23148, -0.10683, 0.00830],
	[250, &"surf", 18.39577, 0.15853, -30.30883, 3.26265, 0.01406, -0.14472, 0.00000],
	[300, &"surf", 20.99169, 0.08551, -30.45118, 2.98555, -0.31204, -0.20137, 0.00000],
	[350, &"wipeout", 23.30765, -1.39893, -30.62382, 1.66465, 0.67776, -0.17669, 0.00000],
	[400, &"wipeout", 24.39609, -0.13017, -30.74756, 1.09696, 1.46820, -0.12918, 0.00000],
	[450, &"surf", 25.93496, 0.14763, -30.98660, 2.75774, 0.24732, -0.48054, 0.00000],
	[500, &"surf", 28.16150, 0.09612, -31.38733, 2.58002, -0.32236, -0.47394, 0.00000],
	[550, &"surf", 30.24505, -0.08214, -31.81163, 2.38751, -0.05653, -0.55313, 0.00000],
	[600, &"surf", 32.16105, -0.07495, -32.31418, 2.22117, 0.09932, -0.64257, 0.00000],
	[650, &"surf", 33.94949, 0.06752, -32.88438, 2.07852, 0.14751, -0.72225, 0.00000]
]

var failures: PackedStringArray = []

class Pond:
	var dry := false
	func sample_ground(x: float, _z: float) -> float: return clampf((x - 0.50) * 0.63, -0.6, 0.68)
	func sample_height(_x: float, z: float, t: float) -> float: return 0.12 * sin(t * 1.8) + (z + 30.0) * 0.02
	func sample_normal(_x: float, _z: float, _t: float) -> Vector3: return Vector3(0, 1, -0.02).normalized()
	func sample_velocity(_x: float, _z: float, t: float) -> Vector3: return Vector3(1.0, 0.12 * 1.8 * cos(t * 1.8), 0)
	func wave_energy(_x: float, _z: float, _t: float) -> float: return 0.8
	func tube_amount(_p: Vector3, _t: float) -> float: return 0.0
	func shell_contact(_p: Vector3, _t: float, _r: float) -> bool: return false
	func layers(p: Vector3, t: float) -> Array[Dictionary]:
		if dry: return []
		return [{"bottom_y": -INF, "top_y": sample_height(p.x, p.z, t), "normal": sample_normal(p.x, p.z, t), "velocity": sample_velocity(p.x, p.z, t), "is_bulk": true}]

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var pond := Pond.new()
	var r := RIDER.new()
	root.add_child(r)
	r.set_wave_field(pond)
	r.haptics_enabled = false
	r.enable_physical_water(pond.layers)
	r.place_on_board(Vector3(0, 0, -30), Vector3.RIGHT, 6.0, 0.0)
	var view := Vector2(1280, 720)
	var samples := []
	var states: PackedStringArray = []
	var last_state := r.state
	r.begin_pointer(0, Vector2(500, 300), view)
	for i in STEPS:
		if i == 40: r.drag_pointer(0, Vector2(620, 250))
		if i == 260: r.drag_pointer(0, Vector2(430, 340))
		# Dry spell forces an airborne phase and a landing, then water returns.
		pond.dry = i >= 300 and i < 330
		r.advance(DT, (i + 1) * DT)
		if r.state != last_state:
			states.append("%d:%s>%s" % [i, last_state, r.state])
			last_state = r.state
		if i % EVERY == 0:
			samples.append([i, String(r.state), r.position.x, r.position.y, r.position.z, r.velocity.x, r.velocity.y, r.velocity.z, r.physical_planing])
	if OS.get_environment("GOLDEN_RECORD") == "1":
		print("TRANSITIONS ", states)
		for s in samples: print("SAMPLE ", s)
		quit(0)
		return
	check(samples.size() == EXPECTED.size(), "sample count %d vs %d" % [samples.size(), EXPECTED.size()])
	for k in mini(samples.size(), EXPECTED.size()):
		var got: Array = samples[k]
		var want: Array = EXPECTED[k]
		check(StringName(got[1]) == want[1], "step %d state %s vs %s" % [want[0], got[1], want[1]])
		for c in range(2, 9):
			check(absf(float(got[c]) - float(want[c])) <= TOLERANCE, "step %d column %d: %f vs %f" % [want[0], c, got[c], want[c]])
	if failures.is_empty():
		print("rider_golden_trace: ok")
		quit(0)
	else:
		for f in failures: printerr("FAIL: ", f)
		quit(1)

func check(condition: bool, detail: String) -> void:
	if not condition:
		failures.append(detail)
