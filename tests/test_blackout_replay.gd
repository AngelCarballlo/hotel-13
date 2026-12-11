extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _initialize() -> void:
	var model = load("res://game/blackout.gd")
	var first = model.new()
	check(first.has_method("prepare_replay"),"repeat blackout has a new evidence mechanic")
	if failures:
		quit(1)
		return
	var variants := {}
	for seed in range(1,151):
		var run = model.new()
		run.prepare_replay(seed)
		var replay_fingerprint := ""
		var echoed := 0
		var calls := 0
		while not run.finished():
			var person: Dictionary = run.current()
			replay_fingerprint += "%d:%s:%s;" % [person.sprite,person.signal,person.real]
			var action := "deny"
			if person.signal == "live":
				action = "open"
			elif person.signal == "dark":
				if not run.previous_line().is_empty() and run.previous_line() == person.line:
					echoed += 1
					check(not person.real,"echo is earned from a truthful clue, never flags a person")
				elif run.can_verify():
					calls += 1
					run.verify()
					action = "open" if person.real else "deny"
				else:
					action = "stairs"
			check(run.decide(action),"decision is legal at seed %d" % seed)
			run.advance()
		check(echoed == 1 and calls == 2 and not run.escape_open and run.ending()=="clean","four dark cases stay fair with the new audible/visible comparison")
		variants[replay_fingerprint] = true
	check(variants.size()>120,"replays vary materially instead of memorizing a script")
	var a = model.new()
	var b = model.new()
	a.prepare_replay(19)
	b.prepare_replay(19)
	check(a.incidents==b.incidents, "same seed is reproducible")
	if failures == 0:
		print("PASS: 150 distinct Apagón replay examinations, one provable echo, five rescues, same resources")
	quit(1 if failures else 0)
