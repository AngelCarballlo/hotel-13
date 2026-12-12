extends "res://tests/guest_ledger_touch.gd"

func test_title() -> String:
	return "The evidence report keeps the optional return legible"

func after_evidence() -> void:
	if not game.has_method("report_evidence_card"):
		expect(false,"The result still has no visual ledger before asking the player to return")
		await tap(Vector2(195,485))
		return
	var piece: Rect2 = game.report_evidence_card()
	expect(piece.has_area() and not piece.intersects(game.FOLLOW) and not piece.intersects(game.REPLAY),
		"The physical register fits above both choices in the compact portrait")
	expect(game._escape_caption().contains("Tu nombre, de ayer"),"The anomalous entry, not generic completion, is why you can go back")
	await tap(piece.get_center())
	expect(game.run.end_state=="escaped" and game.run.level==1,"Touching the clue is not an accidental commitment")
	await tap(Vector2(195,435))
	expect(game.run.level==2 and game.run.end_state.is_empty() and not game.report_evidence_card().has_area(),
		"Only the explicit report action returns upstairs and clears the result")
	await tile(game.run.marker("Q"))
	expect(game.run.end_state=="left" and not game.report_evidence_card().has_area(),"You can leave without having to reach the mirror")
	await tap(Vector2(195,485))
	expect(not game.report_evidence_card().has_area(),"A new run cannot inherit the evidence art")
