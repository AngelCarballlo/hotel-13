extends "res://tests/campaign_touch.gd"

func checkpoint(phase: String, receipt: int = 0, dispatch: bool = false, tag: bool = false, wagon: int = 0, version: int = 1) -> String:
	return JSON.stringify({"version":version,"data":{"phase":phase,"receipt":receipt,"dispatch":dispatch,"tag":tag,"wagon":wagon,"quiet":true}})

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	root.add_child(game)
	await frames(3)
	if not game.has_method("_restore_checkpoint"):
		expect(false,"Account checkpoint restore is not implemented")
	else:
		expect(game._restore_checkpoint(checkpoint("key")) and game.run.level==0 and game.run.has_key and not game.run.has_ledger and game.quiet,"Recover the earned key on its floor")
		expect(game._restore_checkpoint(checkpoint("ledger")) and game.run.level==1 and game.run.has_key and game.run.has_ledger and not game.run.power,"Restore earned ledger without faking current")
		var before=game.run
		expect(not game._restore_checkpoint(checkpoint("room",2,false,false,2)) and game.run==before,"Impossible evidence does not mutate live session")
		expect(not game._restore_checkpoint(checkpoint("room",2,true,true,2,99)) and game.run==before,"Unknown format leaves session untouched")
		expect(not game._restore_checkpoint("[]") and game.run==before,"Malformed record leaves session untouched")
		expect(game._restore_checkpoint(checkpoint("room",2,true,true,2)) and game.run.level==2 and game.run.end_state=="room13" and game.platform_evidence==2,"A real checkpoint retains signed evidence")
		game._follow_floor()
		await tap(game.ROOM_RETURN.get_center())
		expect(game.run.returning_to_street and game.run.end_state.is_empty() and game.platform_evidence==2,"A real touch returns with the recovered evidence")
	game.queue_free()
	await frames(3)
	print("Hotel checkpoint: ", "PASS" if failures==0 else "FAIL")
	quit(failures)
