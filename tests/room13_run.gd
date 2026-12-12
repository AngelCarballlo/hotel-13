extends "res://tests/guest_ledger_touch.gd"

func after_evidence() -> void:
	await tap(Vector2(195,435))
	expect(game.run.level==2 and game.run.has_ledger and not game.run.started,"The real three-floor run continues only on selecting the clue")
	if game.run.level!=2:
		return
	var route:=await travel(Vector2i(3,13),false) and await travel(Vector2i(3,9),false)
	if route and await reach("T"):
		expect(game.run.end_state=="room13","Full run with real key, breaker and ledger reaches the secret room")
		await tap(Vector2(195,485))
