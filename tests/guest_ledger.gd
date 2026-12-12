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
	var drawer := r.marker("R")
	if drawer==Run.NONE:
		expect(false,"There is no optional ledger drawer in the center of the lobby")
		quit(1)
		return
	expect(not r.interact(drawer),"Cannot take evidence from across the lobby")
	r.enemy = Vector2i(1,1)
	r.player = drawer+Vector2i.RIGHT
	expect(r.action_at(drawer)=="ledger" and r.interact(drawer) and r.ledger_time>0.0,"Opening starts a local action")
	r.tick(.25)
	expect(not r.has_ledger and r.ledger_time>0.0,"A quick touch cannot grant the evidence immediately")
	expect(r.walk(Vector2i.UP) and r.ledger_time==0.0 and not r.has_ledger,"Moving away cancels the drawer action")
	r.player = drawer+Vector2i.RIGHT
	expect(r.interact(drawer),"Can reopen after retreat")
	for i in range(8):
		r.tick(.10)
	expect(r.has_ledger and r.action_at(drawer).is_empty() and not r.interact(drawer),"The opened drawer gives the ledger once")
	expect(r.action_at(r.goal())=="locked","Evidence does not unlock the exit")
	r.power = true
	r.player = r.goal()+Vector2i.RIGHT
	expect(r.interact(r.goal()) and r.end_state=="escaped" and r.has_ledger,"A powered exit keeps the evidence")
	var trapped := Run.new()
	trapped._load_floor(1)
	trapped.player = drawer+Vector2i.RIGHT
	trapped.enemy = drawer+Vector2i.RIGHT+Vector2i.UP
	expect(trapped.interact(drawer) and trapped.noise_time>0.0,"Opening near a watchful enemy creates a risk")
	trapped.tick(.50)
	expect(trapped.end_state=="caught" and trapped.ledger_time==0.0 and not trapped.has_ledger,"Being caught during the search clears the unfinished evidence")
	print("Guest ledger rules: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
