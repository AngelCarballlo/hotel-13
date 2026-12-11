extends SceneTree

const Rule = preload("res://game/shift.gd")
const Save = preload("res://game/record.gd")
var failures := 0

func check(passed: bool, message: String) -> void:
	if not passed:
		failures += 1
		printerr("FAIL: ", message)

func _initialize() -> void:
	var s: Variant = Rule.new()
	var local_save: Variant = Save
	check(s.has_method("select_shift"), "there are three independent protocols")
	check(Save.DEFAULT.get("version") == 2, "record schema carries per-shift mastery")
	if not s.has_method("select_shift") or Save.DEFAULT.get("version") != 2:
		quit(1)
		return
	var verdicts := [
		[true,false,false,true,false,false,true,true],
		[true,true,false,false,true,false,false,true],
		[true,true,false,false,true,true,false,false],
	]
	for rule_ix in range(3):
		check(s.select_shift(rule_ix), "pick authored shift %d" % rule_ix)
		check(s.case_count() == 8, "eight cases in shift %d" % rule_ix)
		var fits := 0
		for expected in verdicts[rule_ix]:
			var case: Dictionary = s.current()
			var outcome: Dictionary = s.decide(expected)
			check(outcome.correct and outcome.expected_admit == expected, "%d/%d %s" % [rule_ix,s.index,case.name])
			fits += int(outcome.expected_admit)
			s.advance()
		check(fits == 4 and s.finished() and s.score == 8, "fair deterministic balance and full score %d" % rule_ix)
	s.select_shift(1)
	var signed: Dictionary = s.current()
	check(s.paper_room() == 9, "signed move uses changed room")
	s.decide(true)
	s.advance()
	s.decide(true)
	s.advance()
	var unsigned: Dictionary = s.current()
	check(unsigned.room == signed.room and unsigned.move == signed.move and unsigned.claim == signed.claim, "transfer records match except signature and visitor")
	check(s.paper_room() == 6, "unsigned move must not update room")
	s.select_shift(2)
	check(s.current().arrival == -1 and s.paper_knocks() == 2, "23:59 still uses original knock code")
	s.decide(true)
	s.advance()
	check(s.current().arrival == 0 and s.paper_knocks() == 3, "00:00 uses new knock code immediately")
	s.decide(true)
	s.advance()
	check(s.current().arrival == 1 and s.paper_knocks() == 3, "00:01 uses new code and rejects old knock")
	check(s.decide(false).get("correct") == true, "old knocks after midnight do not pass face value")
	check(s.practice_limit(true) == 0 and s.practice_limit(false) > 0, "practice is untimed")
	check(s.has_method("seed_roster"), "replaying a randomized shift offers a different stable roster")
	if s.has_method("seed_roster"):
		var orders := []
		for seed in [57,57,81]:
			s.select_shift(1)
			s.seed_roster(seed)
			var order := []
			for _i in range(8):
				order.append(s.current().sprite)
				var verdict: Dictionary = s.decide(true)
				check(verdict.expected_admit == verdicts[1][s.current().sprite], "reordered cases retain identity and rules")
				s.advance()
			check(order.size() == 8 and order[0] == 0 and order[1] == 1, "keeps onboarding cases before shuffling")
			orders.append(order)
		check(orders[0] == orders[1] and orders[0] != orders[2], "roster order is reproducible and varies by seed")
	var p := "user://hotel13-depth.json"
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string('{"version":1,"best":6,"shifts":3,"sound":false}')
	f.close()
	var record: Dictionary = Save.read(p)
	check(record.version == 2 and record.best == 6 and record.shifts == 3 and not record.sound, "v1 preserves original best, rounds and sound")
	check(local_save.track(record,1,7,82,false), "stores first result for second shift")
	check(not local_save.track(record,1,8,2,true) and record.slots[1].best == 7, "practice cannot set a timed mark")
	check(not local_save.track(record,1,6,20,false), "accuracy beats speed")
	check(local_save.track(record,1,7,74,false) and record.slots[1].seconds == 74, "same accuracy faster wins")
	check(local_save.track(record,1,8,91,false) and record.slots[1].best == 8, "more aciertos wins even when slower")
	check(Save.write(p,record) and Save.read(p).slots[1] == {"best":8,"seconds":91}, "new mastery survives reload")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	if failures == 0:
		print("PASS: three balanced protocols, deterministic cases, cutoff, old save, per-shift records")
	quit(1 if failures else 0)
