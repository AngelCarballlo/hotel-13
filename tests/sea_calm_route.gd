extends SceneTree
## Beginner route with three fixed directions on one continuous touch. No spawn
## inside the sea, route following, state changes or scripted assist.
const STAGE := preload("res://main.tscn")
const DT := 1.0/60.0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	root.size = Vector2i(1280,720)
	var world: Node3D = STAGE.instantiate()
	root.add_child(world)
	world.set_physics_process(false)
	world.pause_menu.set_paused(true)
	var selected: bool = world.set_sea_conditions(&"calm")
	world.pause_menu.set_paused(false)
	var rider: Node3D = world.rider
	rider.haptics_enabled = false
	var start := Vector2(315,370)
	var last := start + Vector2.UP*150.0
	touch(true,start)
	drag(last)
	var states := PackedStringArray(["walk"])
	var catch_time := -1.0
	var back_time := -1.0
	var run_m := 0.0
	var fell := false
	for frame in range(1,1621):
		var t := frame*DT
		var next := start + (Vector2.UP*150.0 if t < 6.70 else Vector2(150,-30) if t < 8.75 else Vector2(75,124))
		if next != last:
			last = next
			drag(next)
		var previous := rider.position
		world._physics_process(DT)
		if states[-1] != String(rider.state):
			states.append(String(rider.state))
		if rider.state == &"surf":
			if catch_time < 0: catch_time=t
			run_m+=Vector2(rider.position.x-previous.x,rider.position.z-previous.z).length()
		if rider.state == &"wipeout":
			fell=true
			break
		if catch_time > 0 and rider.state == &"walk":
			back_time=t
			break
	touch(false,last)
	var passed := selected and not fell and catch_time > 0.0 and catch_time < 9.0 and back_time > 0 and run_m > 5.0
	print("%s calm touch route; %s; first catch %.3fs; surf distance %.2fm; back on sand %.3fs; fell=%s"
		% ["PASS" if passed else "FAIL",states,catch_time,run_m,back_time,fell])
	world.queue_free()
	await process_frame
	await process_frame
	quit(0 if passed else 1)

func touch(down: bool, point: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index=1
	event.pressed=down
	event.position=point
	root.push_input(event,true)

func drag(point: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index=1
	event.position=point
	root.push_input(event,true)
