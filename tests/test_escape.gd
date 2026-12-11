extends SceneTree

var failures := 0

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",detail)

func _initialize() -> void:
	if not ResourceLoader.exists("res://escape/escape_run.gd"):
		printerr("FAIL: Hotel opens into a physical escape, not a document desk")
		quit(1)
		return
	var model = load("res://escape/escape_run.gd")
	var s = model.new()
	check(s.level==0 and s.end_state=="","fresh entrance is playable")
	check(not s.walk(Vector2i(1,1)),"no diagonal wall clipping")
	check(not s.walk(Vector2i.ZERO),"standing still doesn't consume a step or make noise")
	check(not s.interact(s.goal()),"you cannot open stairs from across the floor")
	s.player = s.marker("K")+Vector2i.DOWN
	check(s.interact(s.marker("K")) and s.has_key,"brass key is physically recovered")
	s.player = s.goal()+Vector2i.DOWN
	check(s.interact(s.goal()) and s.level==1,"key opens the route to a distinct floor")
	s.player = s.goal()+Vector2i.DOWN
	check(not s.interact(s.goal()) and s.end_state.is_empty(),"street shutter needs the power circuit")
	s.player = s.marker("P")+Vector2i.DOWN
	check(s.interact(s.marker("P")) and s.power,"operable circuit lifts the shutter")
	s.player = s.goal()+Vector2i.DOWN
	check(s.interact(s.goal()) and s.end_state=="escaped","escape through physical street shutter")
	check(not s.walk(Vector2i.DOWN),"terminal run cannot accidentally move")
	var hunt = model.new()
	var door: Vector2i = hunt.markers("+")[0]
	hunt.player = door+Vector2i.LEFT
	check(not hunt.walk(Vector2i.RIGHT),"closed door blocks movement")
	check(hunt.interact(door) and hunt.walk(Vector2i.RIGHT),"operating a door changes collision")
	hunt = model.new()
	var bell: Vector2i = hunt.marker("B")
	hunt.player = bell+Vector2i.DOWN
	var previous: Vector2i = hunt.enemy
	check(hunt.interact(bell) and hunt.heard_target==bell,"bell redirects the threat, not just sound playback")
	hunt.tick(.55)
	check(hunt.enemy!=previous and hunt.noise_time>0,"patrol actually advances toward the sound")
	check(not hunt.interact(bell),"one ring per bell while the echo wears out")
	hunt = model.new()
	var hiding: Vector2i = hunt.marker("H")
	hunt.player = hiding
	hunt.enemy = hiding+Vector2i.RIGHT
	hunt.tick(.70)
	check(hunt.end_state.is_empty(),"closet is a reliable line-of-sight break")
	hunt.player = hunt.enemy
	hunt.tick(.01)
	check(hunt.end_state=="caught","physical contact in open space causes loss")
	if failures==0:
		print("PASS: physical locked routes, two stages, bell redirection, hiding, capture, win rules")
	quit(0 if failures==0 else 1)
