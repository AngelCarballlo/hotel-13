extends SceneTree
const Run = preload("res://escape/escape_run.gd")
const DOOR := Vector2i(3,10)
var errors := 0

func expect(ok: bool, why: String) -> void:
	if not ok:
		errors+=1
		printerr("FAIL: ",why)

func scene() -> Run:
	var r := Run.new()
	r.player=Vector2i(2,10)
	r.enemy=Vector2i(4,12)
	r.enemy_clock=.15
	return r

func _initialize() -> void:
	var fast:=scene()
	var slow:=scene()
	if not slow.has_method("begin_easing_door"):
		printerr("FAIL: no timed quiet choice for the existing gate")
		quit(1)
		return
	expect(fast.interact(DOOR) and fast.walkable(DOOR),"The quick door still opens immediately")
	expect(fast.heard_target==DOOR and fast.noise_time>0,"A quick door still attracts a nearby patrol")
	expect(not slow.begin_easing_door(Vector2i(6,2)),"Cannot ease open a remote door through the wall")
	expect(slow.begin_easing_door(DOOR) and not slow.walkable(DOOR),"Start a quiet attempt without opening immediately")
	slow.tick(.18)
	expect(slow.enemy!=fast.enemy and not slow.walkable(DOOR),"Quiet option costs a real beat and keeps the door shut as the guard moves")
	slow.tick(.22)
	slow.tick(.22)
	expect(slow.walkable(DOOR) and slow.noise_time==0.0,"Quiet option actually opens and does not create attractor noise")
	var abort:=scene()
	expect(abort.begin_easing_door(DOOR),"Reach the alternate route")
	abort.tick(.22)
	abort.cancel_easing_door()
	abort.tick(.50)
	expect(not abort.walkable(DOOR) and abort.noise_time==0.0,"Aborting keeps the latch shut")
	var step:=scene()
	step.begin_easing_door(DOOR)
	step.walk(Vector2i.UP)
	step.tick(.7)
	expect(not step.walkable(DOOR),"An actual step cancels the hold instead of opening remotely")
	var watch:=scene()
	watch.enemy=Vector2i(5,10)
	watch.enemy_clock=.9
	watch.begin_easing_door(DOOR)
	expect(not watch.visible_watch,"Closed gate initially blocks visual detection")
	watch.tick(.62)
	expect(watch.walkable(DOOR) and watch.visible_watch and watch.heard_target==watch.player,"The silent door still exposes a player in direct view")
	print("Door noise versus time: ","PASS" if errors==0 else "FAIL (%d)"%errors)
	quit(errors)
