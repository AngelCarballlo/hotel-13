extends SceneTree

var failures := 0

func check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",detail)

func _initialize() -> void:
	var model = load("res://game/blackout.gd") if ResourceLoader.exists("res://game/blackout.gd") else null
	check(model != null,"Apagón has authoritative consequences, not only a UI skin")
	if not model:
		quit(1)
		return
	var route = model.new()
	check(not route.verify(),"do not spend battery when evidence is already visible")
	check(route.decide("open") and route.rescued == 1,"opening a genuine guest rescues them")
	check(not route.decide("stairs") and route.escape_open,"duplicate decisions cannot use limited stair")
	route.advance()
	check(route.decide("deny") and route.breaches == 0,"denying detected impersonator protects the lobby")
	route.advance()
	check(route.verify() and route.charges == 1 and route.certified,"intercom spends one charge and exposes uncertain voice")
	check(not route.verify() and route.charges==1,"one probe per person")
	check(route.decide("open"),"verified genuine guest can enter")
	route.advance()
	check(route.decide("open"),"direct rescue saves scarce equipment")
	route.advance()
	check(route.verify() and route.charges==0 and route.decide("deny"),"second call distinguishes a fake")
	route.advance()
	check(route.decide("deny"),"an empty mirror needs no intercom")
	route.advance()
	check(not route.verify() and route.decide("stairs") and not route.escape_open,"stairs rescues third unknown without battery")
	route.advance()
	check(not route.decide("stairs") and route.decide("open"),"stairs cannot pay twice")
	route.advance()
	check(route.finished() and route.rescued==5 and route.breaches==0 and route.ending()=="clean","best ending can be earned with limited resources")
	var attack = model.new()
	attack.decide("open")
	attack.advance()
	attack.decide("open")
	check(attack.breaches==1 and not attack.finished(),"first mistake changes state but play continues")
	attack.advance()
	attack.decide("deny")
	attack.advance()
	attack.decide("open")
	attack.advance()
	attack.decide("open")
	attack.advance()
	check(attack.finished() and attack.ending()=="breach","second wrong opening ends shift")
	var clear = model.new()
	while not clear.finished():
		clear.decide("deny")
		clear.advance()
	check(clear.rescued==0 and clear.ending()=="stranded","just locking the door cannot win")
	var game := (load("res://game/main.tscn") as PackedScene).instantiate()
	game.save_path = "user://hotel13-blackout-check.json"
	root.add_child(game)
	await process_frame
	check(game.has_node("BlackoutStart") and game.has_node("Start"),"new game is accessible and classics remain available")
	quit(0 if failures==0 else 1)
