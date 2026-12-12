extends SceneTree

const Run = preload("res://escape/escape_run.gd")
var failures := 0

func expect(ok: bool, why: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",why)

func _initialize() -> void:
	var r := Run.new()
	r._load_floor(1)
	var relay := r.marker("F")
	r.player = relay+Vector2i.DOWN
	r.enemy = relay+Vector2i.RIGHT*2
	expect(r.interact(relay) and r.forced_sound and not r.visible_watch,"The off-axis listener initially investigates the relay")
	expect(r.walk(Vector2i.UP) and r.visible_watch and not r.forced_sound,"Moving into sight during the relay alarm directs the watcher at the player")
	var decoy := Run.new()
	decoy._load_floor(1)
	var bell := decoy.marker("B")
	decoy.player = bell
	decoy.enemy = bell+Vector2i.LEFT*2
	expect(decoy.interact(bell) and decoy.forced_sound and not decoy.visible_watch,"Ordinary bell still draws attention away from the player")
	print("Relay alert vs bell: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
