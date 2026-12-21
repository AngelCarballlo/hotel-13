extends Node
## Opt-in filming fixture. Inputs only, from the normal start: never set a rider transform,
## board state, camera position, wave time or speed. The actual world advances at 60 Hz.
const FIELD := preload("res://ocean/wave_field.gd")
const SCENE := preload("res://main.tscn")
const STEP := 1.0 / 60.0
var world
var held := false
var swipe_span := 145.0
var start := Vector2(510,400)
var last := Vector2.ZERO
var forward := Vector3.FORWARD
var in_ticks := 0
var best := 0
var clear_ticks := 0
var exiting := false
var states := PackedStringArray(["walk"])
var peak_m := 0.0
var run_m := 0.0
var entry_t := -1.0
var success := false
var finish_at := 28.0

func _ready() -> void:
	world = SCENE.instantiate()
	add_child(world)
	world.set_physics_process(false)
	# Capture area raster is independent of gesture span; this is in viewport units.
	var screen := get_viewport().get_visible_rect().size
	start = screen * Vector2(0.39,0.64)
	swipe_span = maxf(145, minf(screen.x, screen.y) * 0.18)

func _process(_delta: float) -> void:
	# Play the same two production ticks per recorded 30 Hz frame, even on a software GPU.
	for sub in 2:
		var t: float = world.sim_time + STEP
		var rider = world.rider
		var previous: Vector3 = rider.position
		if t >= 10.0 and not held:
			held = true
			forward = -world.chase.global_transform.basis.z
			forward.y=0.0; forward=forward.normalized()
			send_touch(true, start)
		if held:
			var desired := Vector3(-0.18, 0, -1.0)
			if t > 19.0: desired = Vector3(1.0,0.0,-0.90)
			if t > 19.82: desired = Vector3(1.0,0.0,-0.20)
			if t > 23.85: desired = Vector3(1.0,0.0,1.90)
			var right := Vector3(-forward.z,0,forward.x)
			last = start + Vector2(desired.dot(right),-desired.dot(forward)).normalized()*swipe_span
			var drag := InputEventScreenDrag.new(); drag.index=1; drag.position=last; get_viewport().push_input(drag,true)
		world._physics_process(STEP)
		if states[-1] != String(rider.state):
			states.append(String(rider.state)); print("FILM t=%.3f state=%s" % [t,rider.state])
		var cover: float = FIELD.tube_amount(rider.position+Vector3.UP*0.65,t)
		if rider.state==&"surf" and cover>0.45:
			if in_ticks==0:
				entry_t=t;print("FILM tube entry %.3f" % t)
			in_ticks+=1; best=maxi(best,in_ticks)
			run_m+=Vector2(rider.position.x-previous.x,rider.position.z-previous.z).length(); peak_m=maxf(peak_m,run_m)
			if in_ticks*STEP>=4.15: exiting=true
		else:
			in_ticks=0;run_m=0.0
		if exiting and rider.state==&"surf" and cover<0.05: clear_ticks+=1
		else: clear_ticks=0
		if clear_ticks>=30 and not success:
			success=true; finish_at=t+0.35; print("FILM confirmed open exit %.3fs" % t)
		if t>=finish_at:
			if held: send_touch(false,last)
			var passed := success and best*STEP>=4.0 and peak_m>23.0 and not states.has("wipeout")
			print("FILM %s: %s; tube %.3fs / %.2fm from %.3fs; exit=%s" % ["PASS" if passed else "FAIL",states,best*STEP,peak_m,entry_t,success]); set_process(false); finish.call_deferred(passed); return

func send_touch(down: bool, p: Vector2) -> void:
	var touch:=InputEventScreenTouch.new(); touch.index=1;touch.pressed=down;touch.position=p;get_viewport().push_input(touch,true)

func finish(passed: bool) -> void:
	world.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(0 if passed else 1)
