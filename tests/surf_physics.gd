extends SceneTree
## Deterministic controller contract: still water and a known standing ridge.
## godot --headless --path . -s res://tests/surf_physics.gd

const DT := 1.0 / 60.0
const START := Vector2(220, 320)
const FRAME := Vector2(1000, 620)
var faults: PackedStringArray = []
var controller: Script

class StandingSea:
	var amplitude := 0.0
	func sample_height(_x:float, z:float, _t:float) -> float: return amplitude * cos((z + 30.0) * 0.43)
	func sample_normal(_x:float, z:float, _t:float) -> Vector3: return Vector3(0, 1, amplitude * 0.43 * sin((z + 30.0) * 0.43)).normalized()
	func sample_velocity(_x:float, _z:float, _t:float) -> Vector3: return Vector3.ZERO
	func wave_energy(_x:float, z:float, _t:float) -> float: return clampf(amplitude * (0.53 + 0.16 * cos((z + 30.0) * 0.43)), 0.0, 1.0)
	func tube_amount(_p:Vector3, _t:float) -> float: return 0.0
	func tube_clearance(_x:float, _z:float, _t:float) -> float: return 0.0
	func shell_contact(_p:Vector3, _t:float, _r:float) -> bool: return false

func check(ok:bool, label:String) -> void:
	if not ok:
		faults.append(label)
		push_error(label)

func _initialize() -> void: call_deferred("run")

func make_rider(sea):
	var rider = controller.new()
	root.add_child(rider)
	rider.set_wave_field(sea)
	rider.set_ground_height(func(_x:float, z:float) -> float: return z * (0.29 if z < 0 else 0.07))
	rider.haptics_enabled = false
	return rider

func drive(r, direction:Vector2, id:int=0) -> void:
	r.begin_pointer(id, START, FRAME)
	r.drag_pointer(id, START + direction.normalized() * 130.0)

func tick(r, clock:float, seconds:float) -> float:
	for i in range(roundi(seconds / DT)):
		clock += DT
		r.advance(DT, clock)
	return clock

func launch(r, clock:float) -> float:
	r.begin_pointer(0, START, FRAME)
	clock = tick(r, clock, 0.85)
	r.drag_pointer(0, START + Vector2.UP * 120)
	r.end_pointer(0, START + Vector2.UP * 120)
	return tick(r, clock, DT)

func run() -> void:
	controller = load("res://rider/surf_controller.gd")
	if not controller: quit(1); return
	var sea = StandingSea.new()
	var r = make_rider(sea)
	r.return_to_beach(Vector3(0, 0.28, 4))
	r.set_camera_heading(Vector3.FORWARD)
	drive(r, Vector2.UP)
	var clock := tick(r, 0, 4.5)
	check(r.state == &"swim" and r.paddling and r.position.z < -4, "One forward drag walks from beach into water and paddles")
	sea.amplitude = 1.3
	clock = tick(r, clock, 2)
	check(r.state == &"surf", "A paddling rider catches a wave from its energy")
	r.cancel_input()
	sea.amplitude = 0
	var before: float = r.velocity.length()
	clock = tick(r, clock, 22)
	check(r.state == &"swim" and r.velocity.length() < before * 0.4, "Outside the wave a board coasts down without artificial throttle")
	r.free()
	var speeds := []
	for a in [0.0, 1.5]:
		sea = StandingSea.new(); sea.amplitude = a
		r = make_rider(sea)
		r.place_on_board(Vector3(0, 0, -30), Vector3.RIGHT, 8.5, 0)
		r.set_camera_heading(Vector3.RIGHT)
		clock = launch(r, 0.0)
		check(r.state == &"air" and r.charge == 0.0, "Valid jump releases the board (%s)" % a)
		speeds.append(r.velocity.y)
		clock = tick(r, clock, 2.0)
		check(not r.last_landing.is_empty() and r.last_landing.get("clean", false), "Aligned landing rejoins moving support (%s)" % a)
		r.free()
	check(float(speeds[1]) > float(speeds[0]) + 1.2, "Same held jump gets meaningfully more lift on the crest than on flat water")
	print("charged takeoffs m/s: flat=%.2f crest=%.2f" % [speeds[0], speeds[1]])
	var downhill := []
	for way in [Vector3.BACK, Vector3.FORWARD]:
		sea = StandingSea.new(); sea.amplitude = 1.6
		r = make_rider(sea)
		r.place_on_board(Vector3(0, 0, -26.4), way, 5.2, 0.0)
		tick(r, 0, 0.35)
		downhill.append(Vector2(r.velocity.x, r.velocity.z).length())
		r.free()
	check(float(downhill[0]) > float(downhill[1]) + 0.7, "The same board gains speed down the face and loses it climbing")
	print("face at 350ms m/s: down=%.2f up=%.2f" % [downhill[0], downhill[1]])
	sea = StandingSea.new(); sea.amplitude = 1.6
	r = make_rider(sea)
	r.place_on_board(Vector3(0, 0, -30), Vector3.RIGHT, 7.5, 0.0)
	r.set_camera_heading(Vector3.RIGHT)
	clock = launch(r, 0)
	drive(r, Vector2.RIGHT)
	while r.state == &"air" and clock < 4: clock = tick(r, clock, DT)
	check(r.state == &"wipeout" and not r.last_landing.get("clean", true), "Landing hard across the rail produces an actual wipeout")
	var fall_end:float = clock
	while r.state == &"wipeout" and fall_end - clock < 2.3: fall_end = tick(r, fall_end, DT)
	check(r.state == &"surf" and fall_end - clock >= 1.0 and fall_end - clock <= 2.0, "A fall returns the player safely to the board in 1–2 seconds")
	print("wipeout recovery seconds: %.3f, event=" % (fall_end-clock), r.last_landing)
	r.free()
	# A small aerial that crosses the waterline must complete its real arc;
	# the change of medium alone must never snap a board out of the air.
	sea=StandingSea.new(); r=make_rider(sea); r.set_camera_heading(Vector3.BACK)
	r.place_on_board(Vector3(0,0,-8.4),Vector3.BACK,8.5,0)
	clock=launch(r,0); var flew_over_sand:=false
	for i in 100:
		clock=tick(r,clock,DT)
		if r.position.z>0.0 and r.state==&"air" and r.position.y-r.position.z*0.07>0.10: flew_over_sand=true
		if r.state==&"walk": break
	check(flew_over_sand and r.state==&"walk" and r.last_landing.get("reason", "") == "sand", "A shoreline aerial stays airborne above sand and lands on the ground, not at the waterline")
	r.free()
	var turns:=[]
	for profile in [&"shortboard", &"gun"]:
		sea=StandingSea.new(); sea.amplitude=1.5; r=make_rider(sea); r.set_board_profile(profile)
		r.place_on_board(Vector3(0,0,-30),Vector3.RIGHT,7,0); r.set_camera_heading(Vector3.RIGHT)
		drive(r,Vector2.RIGHT); tick(r,0,0.42); turns.append(Vector3.RIGHT.angle_to(r.heading)); r.free()
	check(turns[0]>turns[1]+0.12,"Shortboard has a tighter progressive turn than a gun under identical input")
	if faults.is_empty(): print("PASS rider: shoreline, catch, glide, crest, slopes, clean landing, wipeout and recovery")
	quit(faults.size())
