extends SceneTree
const Run = preload("res://escape/escape_run.gd")
const DOOR:=Vector2i(7,2)
var errors:=0

func expect(ok:bool,msg:String) -> void:
	if not ok:
		errors+=1
		printerr("FAIL: ",msg)

func trial(player:Vector2i,exit:Vector2i,watcher:Vector2i,slow:bool) -> Run:
	var r:=Run.new()
	r._load_floor(1)
	r.player=player
	r.enemy=watcher
	r.enemy_clock=.18
	expect(not r.knows_player(),"At the same starting instant the closed door blocks sight")
	var crossed:=false
	if slow:
		expect(r.begin_easing_door(DOOR),"Holding enters the real patrol timer")
	else:
		expect(r.interact(DOOR) and r.walk(DOOR-player),"Fast latch permits immediate crossing")
		crossed=true
	for i in range(11):
		r.tick(.10)
		if r.player==DOOR and r.end_state.is_empty():
			if r.walk(exit-DOOR):
				r.interact(DOOR)
		elif slow and not crossed and r.walkable(DOOR):
			crossed=r.walk(DOOR-player)
	return r

func _initialize() -> void:
	var east:=Vector2i(8,2)
	var west:=Vector2i(6,2)
	var far:=Vector2i(3,1)
	var close:=Vector2i(5,1)
	var quiet_first:=trial(east,west,far,true)
	var noisy_first:=trial(east,west,far,false)
	expect(quiet_first.end_state.is_empty() and quiet_first.player==west and noisy_first.end_state=="caught",
		"Crossing west with time to spare can favor avoiding the noise")
	var quiet_late:=trial(west,east,close,true)
	var noisy_late:=trial(west,east,close,false)
	expect(noisy_late.end_state.is_empty() and noisy_late.player==east and quiet_late.end_state=="caught",
		"Fast crossing can win when waiting gives the patrol time to reach you")
	print("Lobby door both answers have a use: ","PASS" if errors==0 else "FAIL (%d)"%errors)
	quit(errors)
