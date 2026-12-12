extends SceneTree
const Run=preload("res://escape/escape_run.gd")
const PATH := [Vector2i(3,12),Vector2i(3,11),Vector2i(3,10),Vector2i(3,9),Vector2i(4,9),Vector2i(4,8),Vector2i(4,7)]

func advance(r:Run,steps:int) -> void:
	for i in range(steps):
		r.tick(.01)

func trial(enemy:Vector2i,clock:float,index:int,later:bool) -> bool:
	var r:=Run.new()
	r._load_floor(1)
	r.player=Vector2i(4,12)
	r.enemy=enemy
	r.enemy_clock=clock
	r.patrol_index=index
	r.started=true
	if later:
		r.begin_winding_bell(Run.WINDABLE_BELL)
		advance(r,60)
	else:
		r.interact(Run.WINDABLE_BELL)
	for at: Vector2i in PATH:
		if r.action_at(at)=="door":
			if not r.begin_easing_door(at):
				return false
			advance(r,61)
		if not r.walk(at-r.player):
			return false
		advance(r,16)
	if not r.interact(r.marker("R")):
		return false
	advance(r,71)
	return r.has_ledger and r.end_state.is_empty()

func _initialize() -> void:
	var guard := Vector2i(3,1)
	var quick := trial(guard,.22,0,false) and not trial(guard,.22,0,true)
	var delayed := trial(guard,.08,1,true) and not trial(guard,.08,1,false)
	if not quick or not delayed:
		printerr("FAIL: different starting snapshots need viable immediate and delayed routes")
	print("Timing the bell can favor either route: ","PASS" if quick and delayed else "FAIL")
	quit(0 if quick and delayed else 1)
