extends SceneTree

const Rule = preload("res://game/shift.gd")
var failures := 0

func check(passed: bool, message: String) -> void:
	if not passed:
		failures += 1
		printerr("FAIL: ",message)

func deck(protocol: int,seed: int) -> Array:
	var shift := Rule.new()
	shift.select_shift(protocol)
	shift.seed_roster(seed)
	var cases := []
	while not shift.finished():
		var seen := shift.current()
		var result := shift.decide(true)
		seen["admitted"] = result.expected_admit
		seen["paper_room"] = shift.paper_room()
		seen["paper_knocks"] = shift.paper_knocks()
		cases.append(seen)
		shift.advance()
	return cases

func _initialize() -> void:
	for protocol in range(3):
		var base := deck(protocol,0)
		var fresh := deck(protocol,1801)
		check(fresh == deck(protocol,1801), "same seed restores identical dossiers")
		var base_by_portrait := {}
		for g in base:
			base_by_portrait[g.sprite] = g
		var changed_decisions := 0
		for g in fresh:
			changed_decisions += int(g.admitted != base_by_portrait[g.sprite].admitted)
		check(changed_decisions >= 2, "replay changes decisions, not only order: protocol %d" % protocol)
		var signatures := {}
		for seed in range(120):
			var used_portraits := {}
			var seats := {}
			var arrived := -60
			var grants := 0
			var faults := {}
			var signature := []
			var shift := Rule.new()
			shift.select_shift(protocol)
			shift.seed_roster(seed+1)
			while not shift.finished():
				var g := shift.current()
				used_portraits[g.sprite] = true
				seats[g.room] = true
				if g.move:
					check(g.move in range(1,14) and g.move != g.room, "transfer names a legal different room")
				if protocol == 2:
					check(g.arrival > arrived,"midnight arrival timestamps stay chronological")
					arrived = g.arrival
					check(g.knocks != g.rotation and g.rotation in [1,2,3], "old and new codes are distinguishable")
				check(g.knocks in [1,2,3] and g.heard in [1,2,3], "codes fit the visible and audible meter")
				var mismatch := int(g.claim != shift.paper_room()) + int(g.shadows != g.party) + int(g.hand) + int(g.heard != shift.paper_knocks())
				check(mismatch <= 1,"replay clues explain a single discrepancy")
				var accepted := mismatch == 0
				grants += int(accepted)
				faults[shift.decide(accepted).reason] = true
				signature.append([g.sprite,g.room,g.claim,g.heard,g.rotation,accepted])
				shift.advance()
			check(shift.score == 8 and grants == 4 and used_portraits.size() == 8 and seats.size() == 8,"every seed is balanced, legal and solvable at 8/8")
			check(faults.size() >= 5,"all four incident types give readable explanations")
			signatures[JSON.stringify(signature)] = true
		check(signatures.size() >= 100,"retries expose genuinely different papers")
	if failures == 0:
		print("PASS: 360 deterministic, balanced replay decks; unique rooms, changed verdicts, one clear discrepancy, chronological midnight")
	quit(1 if failures else 0)
