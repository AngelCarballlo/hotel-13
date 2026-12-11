extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	var rules_script := load("res://game/shift.gd") as Script if ResourceLoader.exists("res://game/shift.gd") else null
	var save_script := load("res://game/record.gd") as Script if ResourceLoader.exists("res://game/record.gd") else null
	check(rules_script != null, "shift starts an 8-guest round")
	check(save_script != null, "record validates and persists local progress")
	if rules_script != null:
		var s: Variant = rules_script.new()
		s.start()
		check(s.current().get("name") == "Elena Vidal", "first guest has a visible documented reservation")
		check(s.decide(true).get("correct") == true, "admit a normal guest")
		check(s.decide(false).is_empty() and s.index == 0, "double taps cannot rewrite a decision")
		check(s.advance(), "explicit next decision")
		check(s.current().get("name") == "Mara Bell", "second guest has mirror anomaly")
		check(s.decide(false).get("correct") == true, "deny a visible mirror anomaly")
		s.advance()
		while not s.finished():
			var guest: Dictionary = s.current()
			var expected: bool = guest.shadows == guest.party and guest.claim == guest.room and guest.heard == guest.knocks and not guest.hand
			check(s.decide(expected).get("correct") == true, "data and rules agree for " + str(guest.name))
			s.advance()
		check(s.score == 8 and s.results.size() == 8, "eight decisions, full score")
		check(s.decide(true).is_empty(), "finished shift rejects further decisions")
		s.start()
		s.decide(false)
		s.advance()
		s.expire()
		check(s.finished() and s.score == 0 and s.results.size() == 1, "expiry retains completed decisions only")
		s.start()
		check(s.index == 0 and s.score == 0 and s.results.is_empty(), "replay clears the shift")
	if save_script != null:
		var p := "user://hotel13-test-record.json"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p + ".tmp"))
		check(save_script.read(p) == {"version":1,"best":0,"shifts":0,"sound":true}, "missing save is a fresh record")
		check(save_script.write(p,{"version":1,"best":6,"shifts":3,"sound":false}), "save writes atomically")
		check(save_script.read(p) == {"version":1,"best":6,"shifts":3,"sound":false}, "restart restores versioned best and preferences")
		var f := FileAccess.open(p,FileAccess.WRITE)
		f.store_string('{"version":1,"best":999,"shifts":-2,"sound":"false"}')
		f.close()
		check(save_script.read(p) == {"version":1,"best":0,"shifts":0,"sound":true}, "invalid values cannot poison record")
		f = FileAccess.open(p,FileAccess.WRITE)
		f.store_string('{"version":2,"best":7,"shifts":4,"sound":false}')
		f.close()
		check(save_script.read(p).best == 0, "unknown save version is ignored")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	if failures == 0:
		print("PASS: eight guests, duplicate decision, expiry, replay, versioned record")
	quit(1 if failures else 0)
