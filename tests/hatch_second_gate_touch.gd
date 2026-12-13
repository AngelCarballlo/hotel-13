extends "res://tests/evidence_keyboard_touch.gd"

func test_title() -> String:
	return "A wrong turn at the second grille still allows retreat"

func hatch_cell(x: int,y: int) -> void:
	await tap(Vector2(58+54*x,245+54*y))

func after_evidence() -> void:
	await tap(Vector2(195,435))
	if not (await travel(Vector2i(3,13),false) and await travel(Vector2i(3,9),false) and await reach("T")):
		expect(false,"Fresh covered route reaches Room 13")
		return
	await tap(Vector2(280,369))
	await frames(12)
	await tap(Vector2(195,370))
	await tap(Vector2(195,435))
	if not is_instance_valid(game.hatch_overlay):
		expect(false,"Inspected dark glass opens the actual postigo")
		return
	var model=game.hatch_overlay.hatch
	await hatch_cell(1,0)
	await tap(Vector2(90,409))
	await hatch_cell(2,0)
	await hatch_cell(3,0)
	expect(model.position==Vector2i(3,0) and model.rubbing,"Timed first grille passes without spending proof")
	await tap(Vector2(90,409))
	expect(model.lit(Vector2i(4,0)),"Second grille lights before the failed step")
	await hatch_cell(4,0)
	expect(model.exposed and model.position==Vector2i(3,0) and not model.rubbing,"The second mistake marks proof and stays in the middle")
	await hatch_cell(4,0)
	expect(model.position==Vector2i(3,0),"The damaged shortcut cannot still advance through a dark second gate")
	await hatch_cell(2,0)
	expect(model.position==Vector2i(3,0),"Backing into a currently lit first grille is not safe either")
	await hatch_cell(2,0)
	expect(model.position==Vector2i(2,0),"Once it goes dark, the first grille allows retreat instead of trapping the player")
	if model.position!=Vector2i(2,0):
		await tap(Vector2(75,115))
		await tap(Vector2(195,485))
		return
	await hatch_cell(1,0)
	await hatch_cell(0,0)
	await hatch_cell(0,1)
	for x in [1,2,3,4,5]:
		await hatch_cell(x,1)
	await hatch_cell(5,0)
	expect(model.finished and not model.rubbing,"The same attempt can finish via cover without reviving intact proof")
	await tap(Vector2(75,115))
	expect(game.room_receipt==1 and game.run.end_state=="room13","Returning carries a legitimately smudged receipt")
	await tap(Vector2(195,485))
	expect(game.run.level==0,"Original fresh restart is still available")
