extends SceneTree
## Refactor safety net: a scripted ride (steering, a forced airborne spell, landing)
## must follow the same trajectory. Run with GOLDEN_RECORD=1 to print new samples.

const RIDER := preload("res://rider/surf_controller.gd")
const DT := 1.0 / 60.0
const STEPS := 700
const EVERY := 50
const TOLERANCE := 0.002

# [step, state, x, y, z, vx, vy, vz, planing]
# Opening samples from main 6909150; the held stroke now steers local wipeout recovery after step 350.
const EXPECTED := [
	[0, &"surf", 0.09953, 0.05541, -29.99995, 5.98048, 0.02452, -0.00374, 0.74074],
	[50, &"surf", 4.73001, 0.18148, -30.04061, 5.18766, 0.18112, -0.08324, 0.44323],
	[100, &"surf", 8.79405, 0.06747, -30.12605, 4.58574, -0.34830, -0.12277, 0.22522],
	[150, &"surf", 12.37499, -0.08446, -30.24659, 4.03838, 0.00526, -0.16670, 0.07488],
	[200, &"surf", 15.54889, 0.02464, -30.40103, 3.60359, 0.22945, -0.20961, 0.00910],
	[250, &"surf", 18.40347, 0.15281, -30.59532, 3.26767, 0.01178, -0.25605, 0.00000],
	[300, &"surf", 21.00385, 0.07789, -30.83178, 2.99104, -0.31430, -0.31457, 0.00000],
	[350, &"wipeout", 23.31298, -1.40880, -31.09360, 1.64338, 0.67803, -0.20889, 0.00000],
	[400, &"wipeout", 23.51859, -0.18861, -30.72808, -0.82582, 1.39470, 0.97404, 0.00000],
	[450, &"surf", 21.35013, 0.19338, -29.38861, -3.38989, -0.15886, 1.81397, 0.65304],
	[500, &"surf", 18.69057, 0.15064, -27.89603, -2.85132, -0.17863, 2.06616, 0.51353],
	[550, &"surf", 16.54309, 0.04701, -26.21462, -2.36112, 0.04294, 1.86827, 0.31363],
	[600, &"surf", 14.75806, 0.06885, -24.76673, -1.93141, 0.03874, 1.60728, 0.15002],
	[650, &"surf", 13.33957, 0.25538, -23.53948, -1.49872, 0.28442, 1.33857, 0.03606]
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
