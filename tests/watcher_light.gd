extends SceneTree

const Run = preload("res://escape/escape_run.gd")
var failures := 0

func expect(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",why)

func _initialize() -> void:
	var r := Run.new()
	if not r.has_method("watched_tiles"):
		expect(false,"There is no model-driven floor preview of sight")
		quit(1)
		return
	r.enemy = Vector2i(9,4)
	r.player = Vector2i(10,5)
	var footprint: Array[Vector2i] = r.watched_tiles()
	expect(Vector2i(9,5) in footprint and r.player not in footprint,"Orthogonal sight should flag the next step rather than the diagonal tile")
	expect(Vector2i(6,4) not in footprint and Vector2i(0,0) not in footprint,"Walls stop marks and are never themselves marked")
	r.player = Vector2i(9,5)
	expect(r.knows_player(),"The marked step is genuinely watched")
	r._load_floor(1)
	r.enemy = Vector2i(4,4)
	var lamp_extension := Vector2i(4,1)
	expect(lamp_extension in r.watched_tiles(),"Sight reaches toward the lit corridor")
	r.enemy = Vector2i(4,5)
	expect(lamp_extension in r.watched_tiles(),"A lit tile beyond the normal dark range still shows the warning")
	expect(Vector2i(3,3) not in r.watched_tiles(),"The linen refuge never receives a warning mark")
	r.forced_sound = true
	r.heard_target = r.marker("B")
	expect(lamp_extension not in r.watched_tiles() and Vector2i(4,4) in r.watched_tiles(),"A bell removes distant sight but not direct proximity")
	r.heard_target = r.marker("F")
	expect(lamp_extension in r.watched_tiles(),"The relay alarm does not remove distant sight")

	for floor in range(2):
		r._load_floor(floor)
		var watched: Array[Vector2i] = r.watched_tiles()
		for y in range(Run.MAPS[floor].size()):
			for x in range(13):
				var tile := Vector2i(x,y)
				if tile==r.enemy or not r.walkable(tile):
					continue
				r.player = tile
				expect(r.knows_player()==(tile in watched),"Detection and preview differ at "+str(tile))
	print("Watcher floor light rules: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
