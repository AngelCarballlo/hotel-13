extends SceneTree

const Run=preload("res://escape/escape_run.gd")
var failures:=0
func expect(ok:bool,what:String)->void:
	if not ok:
		failures+=1
		printerr("FAIL: ",what)

func _initialize()->void:
	var r:=Run.new()
	if not "capture_cause" in r:
		expect(false,"Every capture still gets the same generic advice")
	else:
		r._load_floor(1)
		r.player=Vector2i(4,8)
		r.enemy=Vector2i(5,8)
		r.doors[Vector2i(4,8)]=true
		expect(r.capture_cause.is_empty(),"No extra knowledge while alive")
		expect(r.walk(Vector2i.RIGHT) and r.end_state=="caught" and r.capture_cause=="contact","Stepping into the patrol is not labelled a noise chase")
		r._load_floor(1)
		r.player=r.marker("R")
		r.enemy=Vector2i(6,6)
		r.enemy_clock=.015
		expect(r.interact(r.marker("R")),"Opening the ledger gives the guard a real lead")
		# Face it away so it hasn't caught the character by sight.
		r.tick(.10)
		r.tick(.35)
		expect(r.end_state=="caught" and r.capture_cause=="sound","The noise lead that actually reached the player gets the sound hint")
		r._load_floor(1)
		r.player=Vector2i(4,4)
		r.enemy=Vector2i(5,4)
		r.enemy_facing=Vector2i.LEFT
		r.enemy_clock=.015
		r.started=true
		expect(r.knows_player(),"Vision fixture has a clear line")
		r.tick(.10)
		expect(r.end_state=="caught" and r.capture_cause=="sight","The last confirmed visual lead is distinguished")
		r._load_floor(1)
		r.player=Vector2i(4,13)
		r.enemy=Vector2i(3,12)
		r.enemy_clock=.015
		expect(r.interact(r.player),"A bell gives the real forced lure lead")
		r.tick(.10)
		r.tick(.35)
		expect(r.end_state=="caught" and r.capture_cause=="lure","Staying by the bell is not blamed on your own footsteps")
		r._load_floor(1)
		expect(r.capture_cause.is_empty(),"A new attempt forgets the previous catch")
	print("Capture hint from the patrol's actual lead: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
