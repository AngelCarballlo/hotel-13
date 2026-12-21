extends SceneTree
## Full sampler/controller integration, not a rider animated along predetermined coordinates.
## A held screen direction is adjusted from the visible moving pocket. No transform
## changes after placement; movement, collisions, jumps, and contact are the real ones.
const FIELD := preload("res://ocean/wave_field.gd")
const RIDER := preload("res://rider/surf_controller.gd")
const DT := 1.0 / 60.0
const START := Vector2(300, 330)
var faults: PackedStringArray = []

func check(ok:bool, label:String) -> void:
	if not ok: faults.append(label); push_error(label)

func _initialize() -> void: call_deferred("run")

func run() -> void:
	FIELD.configure(0.55, 0)
	var rider := RIDER.new(); root.add_child(rider); rider.set_wave_field(FIELD)
	rider.return_to_beach(Vector3(0, 0, 6)); rider.set_camera_heading(Vector3.FORWARD)
	rider.begin_pointer(1, START, Vector2(1000,600)); rider.drag_pointer(1, START + Vector2.UP * 130)
	var t := 0.0; var swim := false; var caught := false
	for i in 900:
		t += DT; rider.advance(DT,t)
		if rider.state == &"swim": swim = true
		if rider.state == &"surf": caught = true; break
	check(swim and caught, "A continuous forward touch from normal beach spawn reaches the first real swell")
	print("first real swell: t=%.2fs, deck=%s" % [t, rider.position])
	t = 0.0
	# Begin on the open face, outside the shell; this verifies entry, not simply
	# that a board placed in a tube can remain there for a frame.
	rider.place_on_board(FIELD.tube_lane(-6.0, 0) + Vector3.BACK*2.6, Vector3.RIGHT, 6.3, 0)
	check(FIELD.tube_amount(rider.position+Vector3.UP*0.65,0) < 0.02, "Real traversal begins outside the tube")
	rider.set_camera_heading(Vector3.RIGHT); rider.begin_pointer(1, START, Vector2(1000,600)); rider.drag_pointer(1, START+Vector2.UP*130)
	var entered := false; var current := 0; var longest := 0; var fell := false; var end_open := false
	var clear_frames := 0; var min_room := INF; var longest_m := 0.0; var run_x := 0.0
	for i in 800:
		t += DT
		# For the first few seconds trim toward the open face as a player would;
		# then explicitly steer down and out to test that the tube is not a rail.
		var lane: Vector3 = FIELD.tube_lane(rider.position.x,t)
		var lead: Vector3 = FIELD.tube_lane(rider.position.x+0.65,t+0.10)
		var trim := clampf((lane.z-rider.position.z)*0.46+(lead.z-lane.z)*2.1,-0.65,0.65)
		if t > 5.0: trim = 1.9
		rider.drag_pointer(1, START+Vector2(trim,-1.0).normalized()*145)
		rider.advance(DT,t)
		var coverage := FIELD.tube_amount(rider.position+Vector3.UP*0.65,t)
		if rider.state == &"wipeout": fell = true; break
		if rider.state == &"surf" and coverage > 0.45:
			entered = true
			if not current: run_x=rider.position.x
			current += 1; longest=maxi(current,longest); longest_m=maxf(longest_m,rider.position.x-run_x)
			min_room = minf(min_room,FIELD.tube_clearance(rider.position.x,rider.position.z,t))
		else: current=0
		if t>5.0 and entered and coverage<0.05 and rider.state==&"surf": clear_frames += 1
		else: clear_frames=0
		if clear_frames >= 30: end_open=true; break
	check(not fell, "The center and open shoulder are rideable without false roof contacts")
	check(longest*DT >= 4.0 and longest_m > 22.0, "One unbroken on-board pass lasts at least four seconds through the actual shell")
	check(end_open,"The surfer can leave the tube on the open face without a wipeout")
	print("tube real rider: longest %.3fs, %.1fm, min roof height %.2fm, exit=%s fall=%s" % [longest*DT,longest_m,min_room,end_open,fell])
	# Negative control: steering into the solid, rolled lip is not an invisible pass-through.
	t=0.0
	rider.place_on_board(FIELD.tube_lane(-6.0,0)+Vector3.FORWARD*1.7,Vector3.RIGHT,6.3,0)
	for i in 45:
		t+=DT; rider.advance(DT,t)
		if rider.state==&"wipeout": break
	check(rider.state==&"wipeout" and rider.last_landing.get("reason", "") == "lip", "The real curled lip can still knock the rider off")
	var fall_point:=rider.position
	for i in 115: t+=DT; rider.advance(DT,t)
	check(rider.state==&"surf" and rider.position.distance_to(fall_point)<9.0, "A hit on the actual lip recovers nearby with no immediate second fall")
	# The field's quiet open water still has a tiny orbital background movement.
	# It must not act as a perpetual forward motor after the rider leaves the break.
	t=0.0
	rider.place_on_board(Vector3(0,0,-140),Vector3.RIGHT,4.0,0)
	for i in 1800: t+=DT; rider.advance(DT,t)
	check(rider.state==&"swim" and Vector2(rider.velocity.x,rider.velocity.z).length() < 0.6, "A real open-water lull can end planing and leave the board drifting")
	rider.free()
	if faults.is_empty(): print("PASS actual break: beach→wave and controlled tube traversal→open face")
	quit(faults.size())
