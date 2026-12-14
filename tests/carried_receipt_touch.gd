extends "res://tests/evidence_keyboard_touch.gd"

func test_title() -> String:
	return "Room 13 receives the physical service-hatch receipt and can match its date"

func expect_replay(wording: String, purpose: String) -> void:
	if not game.has_method("replay_copy"):
		expect(false,purpose+" still presents reset as returning to the hotel")
		return
	var actual: String=game.replay_copy()
	var width: float=ThemeDB.fallback_font.get_string_size(actual,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x
	expect(actual==wording and width<=game.REPLAY.size.x-20.0,purpose+" names the reset without clipping")

func after_evidence() -> void:
	expect_replay("Jugar de nuevo","The exit offers a real return distinct from reset")
	await tap(Vector2(195,435))
	expect(game.run.cell(Vector2i(5,11))=="#","The ordinary wing has no crossover without a signed dispatch")
	if not (await travel(Vector2i(3,13),false) and await travel(Vector2i(3,9),false) and await reach("T")):
		expect(false,"Covered route must reach Room 13")
		return
	await tap(Vector2(280,369))
	await frames(12)
	await tap(Vector2(195,370))
	await tap(Vector2(195,435))
	if not is_instance_valid(game.hatch_overlay):
		expect(false,"Dark inspection must open the real hatch")
		return
	var carries_receipt: bool=game.has_method("room_receipt_card") and "room_receipt" in game
	await tap(Vector2(75,115))
	if carries_receipt:
		expect(not game.room_receipt_card().has_area(),"Returning before completion does not invent a receipt")

	await tap(Vector2(195,435))
	await tap(Vector2(111,245))
	await tap(Vector2(270,409))
	for x in [2,3,4,5]:
		await tap(Vector2(58+54*x,245))
	expect(game.hatch_overlay.hatch.finished and not game.hatch_overlay.hatch.rubbing,"Spending the rubbing finishes quickly but leaves smudged proof")
	await tap(Vector2(75,115))
	if not carries_receipt:
		expect(false,"After the physical completed receipt, returning cannot carry it into Room 13")
		await tap(Vector2(195,485))
		return

	var card: Rect2=game.room_receipt_card()
	expect(game.room_receipt==1 and card.has_area() and not card.intersects(game.ROOM_GLASS) and not card.intersects(game.ROOM_LAMP) and not card.intersects(game.REPLAY),"Smudged paper is physically visible without covering room actions")
	await tap(card.get_center())
	if not ("room_audit_open" in game) or not game.room_audit_open:
		expect(false,"The actual smudged paper opens an optional drawer inspection")
		return
	await tap(Vector2(129,425))
	expect(not game.room_dispatch and game.room_receipt==1,"Smudged paper cannot match a slot or disappear")
	await tap(Vector2(195,602))
	await press_key(KEY_E)
	expect(game.hatch_overlay==null and game.room_audit_open,"Both entry controls require a matched dispatch")
	await press_key(KEY_ESCAPE)
	expect(not game.room_audit_open and game.run.end_state=="room13","Back keeps the room ending")
	if OS.get_cmdline_user_args().has("smudged"):
		await press_key(KEY_ESCAPE)
		expect(game.run.level==2 and game.run.end_state.is_empty() and not game.run.started,"The room shortcut resumes the wing without an automatic step")
		if game.run.end_state.is_empty() and await travel(Vector2i(3,9),false) and await travel(Vector2i(3,13),false) and await reach("Q"):
			expect(game.withdrawal_receipt_line()=="Calco borroso","The real early exit describes only the smudged clue, not a dispatch or signature")
		await tap(Vector2(195,485))
		expect(game.run.level==0 and game.room_receipt==0,"Restart empties a smudged withdrawal too")
		return
	await tap(Vector2(195,435))
	await tap(Vector2(111,245))
	await tap(Vector2(90,409))
	for x in [2,3,4,5]:
		await tap(Vector2(58+54*x,245))
	expect(game.hatch_overlay.hatch.finished and game.hatch_overlay.hatch.rubbing,"Timing keeps the legible rubbing")
	await tap(Vector2(195,500))
	await tap(Vector2(75,115))
	expect(game.room_receipt==2 and game.room_receipt_card().has_area(),"Completed best evidence survives a hatch retry and return")
	await tap(Vector2(280,369))
	expect(game.room_light_on and game.room_receipt==2 and game.room_receipt_card().has_area(),"A physical document persists in light, unlike the mirror print")
	await press_key(KEY_F)
	expect(game.room_audit_open,"Keyboard can open the same inspection")
	await tap(Vector2(261,425))
	expect(not game.room_dispatch and game.room_receipt==2,"The other date returns the legible copy")
	await press_key(KEY_1)
	expect(game.room_dispatch and game.room_receipt==2 and game.run.end_state=="room13","Matching the date opens and keeps a distinct dispatch slip")
	await tap(Vector2(195,602))
	if not is_instance_valid(game.hatch_overlay) or not ("platform" in game.hatch_overlay) or game.hatch_overlay.platform==null:
		expect(false,"A touch at the lower edge of the stamped dispatch must enter the platform")
		return
	var platform=game.hatch_overlay.platform
	expect(platform.position==0 and platform.clock()=="03:15","The passage starts at its own clock and upstream landing")
	var deck=game.hatch_overlay
	var initially_quiet: bool=game.quiet
	await tap(Vector2(293,104))
	expect(game.quiet!=initially_quiet and platform.position==0 and platform.clock()=="03:15","Mobile mute on the actual platform stays in the scene and on the same beat")
	await tap(Vector2(293,104))
	expect(game.quiet==initially_quiet,"A second touch restores the room audio preference")
	await tap(Vector2(250,625))
	await tap(Vector2(270,409))
	expect(platform.opened and platform.alert>0,"A real early lever pull opens the latch but draws the watcher")
	await tap(Vector2(166,245))
	expect(platform.position==1 and platform.notice=="El vigilante corta el paso.","Crossing before the watcher leaves blocks the step without displacing you")
	await tap(Vector2(90,409))
	await tap(Vector2(166,245))
	expect(platform.position==2 and platform.alert==0,"Waiting lets the noisy route recover without teleport or restart")
	await tap(Vector2(75,115))
	expect(game.room_dispatch and game.room_audit_open and not game.platform_tag,"Retreat keeps the dispatch but does not award an unseen tag")
	await press_key(KEY_E)
	platform=game.hatch_overlay.platform
	await press_key(KEY_RIGHT)
	await tap(Vector2(90,409))
	expect(platform.clock()=="03:17","Wait in the recess advances to the dispatch's motor time")
	deck=game.hatch_overlay
	if not deck.has_method("motor_audible"):
		expect(false,"Motor in motion has an actual audio cue independent of visual clue")
	else:
		# The base route is muted. Verify cue availability and preference on real input, not a phase fixture.
		expect(not deck.motor_audible(),"The same visual timing cue is available with motor audio off")
		await press_key(KEY_M)
		expect(deck.motor_audible() and platform.clock()=="03:17","Keyboard sound enables motor without consuming a move")
		var motor: AudioStreamWAV=deck._motor_sound()
		expect(motor.loop_mode==AudioStreamWAV.LOOP_FORWARD and motor.loop_end==7000 and motor.data.decode_s16(500)!=0,"The audible cue has a real, gapless motor waveform")
		game.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		expect(not deck.motor_audible() and platform.clock()=="03:17","Backgrounding stops motor without consuming the visible beat")
		game.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		expect(deck.motor_audible() and platform.clock()=="03:17","Returning resumes the same unmuted beat")
		await tap(Vector2(293,104))
		expect(not deck.motor_audible() and game.quiet and platform.position==1,"Touch mute stops the motor without losing the setup")
		await tap(Vector2(293,104))
		expect(deck.motor_audible(),"The remaining route starts with audible motor")
	await press_key(KEY_E)
	expect(platform.opened and platform.alert==0,"Motor at the stamped time masks the same lever")
	if deck.has_method("motor_audible"):
		expect(not deck.motor_audible(),"Ending the motor phase removes its audible cue")
	for x in [2,3,4]:
		await tap(Vector2(58+54*x,245))
	expect(platform.clock()=="03:17" and platform.motor_running(),"The motor is still a usable timing cue on the approach")
	for index in 3:
		await tap(Vector2(90,409))
	await tap(Vector2(58+54*5,245))
	expect(platform.finished and platform.position==5,"The tag requires physically reaching the far car")
	expect(platform.clock()=="03:17" and not platform.motor_running() and not deck.motor_audible(),"The motor cue ends at the wagon even when arrival is at 03:17")
	await press_key(KEY_ESCAPE)
	expect(game.platform_tag and game.room_audit_open and game.run.end_state=="room13","Return retains the recovered tag without replacing the room ending")
	if not ("platform_evidence" in game):
		expect(false,"An optional wagon document can be collected without replacing the existing tag")
		return
	expect(game.platform_evidence==0,"Simply returning with the tag never invents destination or signature")
	await revisit_wagon()
	await tap(Vector2(90,409))
	await press_key(KEY_ESCAPE)
	expect(game.platform_evidence==1 and game.platform_tag,"A silent rubbing brings only the destination back")
	await revisit_wagon()
	await tap(Vector2(270,409))
	var flap=game.hatch_overlay.platform
	expect(flap.flap_open and flap.alert==2,"The open vent draws the watcher to the wagon")
	await tap(Vector2(270,409))
	expect(not flap.flap_open and flap.evidence<2,"Trying to copy under the watcher closes the vent without granting a signature")
	await press_key(KEY_E)
	await tap(Vector2(90,409))
	await press_key(KEY_SPACE)
	expect(flap.flap_open and flap.alert==0,"Taking cover twice gives a safe chance to copy")
	await press_key(KEY_E)
	await press_key(KEY_ESCAPE)
	expect(game.platform_evidence==2 and game.platform_tag and game.room_dispatch,"Signed destination persists with the separately earned tag and dispatch")
	await revisit_wagon()
	await tap(Vector2(90,409))
	await press_key(KEY_ESCAPE)
	expect(game.platform_evidence==2,"A later unsigned rubbing never downgrades the retained signed one")
	await tap(Vector2(195,493))
	expect(not game.room_audit_open and game.room_dispatch,"Tapping back closes without overwriting the optional result")
	await tap(card.get_center())
	expect(game.room_audit_open and game.room_dispatch,"Reopening still shows the physical slip")
	await tap(Vector2(195,493))
	expect_replay("Jugar de nuevo","The room with the retained calco")
	var threshold: Vector2i = game.run.player
	var guard: Vector2i = game.run.enemy
	var beat: float = game.run.enemy_clock
	await tap(Vector2(195,562))
	expect(game.run.level==2 and game.run.end_state.is_empty(),"A real touch leaves the room with the retained evidence")
	if game.run.end_state.is_empty():
		await frames(36)
		expect(game.run.player==threshold and game.run.enemy==guard and game.run.enemy_clock==beat and not game.run.started,"The live wing and its beat do not move until the next deliberate action")
		expect(game.platform_evidence==2 and game.room_dispatch and not game.room_receipt_card().has_area(),"Returning to play keeps evidence without keeping the room overlay")
		var returned := false
		if OS.get_cmdline_user_args().has("old-wing"):
			returned = await travel(Vector2i(3,9),false) and await travel(Vector2i(3,13),false)
		else:
			returned = await signed_crossover()
		if returned and await reach("Q"):
			expect(game.run.end_state=="left" and game.run.has_ledger and game.withdrawal_evidence_card().has_area(),"The actual street exit closes the return route with the ledger")
			if game.has_method("withdrawal_receipt_line"):
				var line: String = game.withdrawal_receipt_line()
				expect(line=="Vagón 06 · Muelle Norte · A. Lago" and ThemeDB.fallback_font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x < 270.0,"Only the earned signed wagon note fits below the ledger")
			else:
				expect(false,"The street result must visibly present the earned wagon note")
	await tap(Vector2(195,485))
	expect(game.run.level==0 and game.room_receipt==0 and not game.room_receipt_card().has_area() and not game.room_dispatch and not game.room_audit_open and not game.platform_tag and game.platform_evidence==0,"A fresh run never inherits the receipt or dispatch")

	# The completed touch route above is not a failure fixture. Separately
	# select the lost state to verify its distinct one-button action copy.
	game.run.lose()
	expect_replay("Reintentar","The capture result")
	await tap(Vector2(195,485))
	expect(game.run.end_state.is_empty() and not game.run.has_ledger,"Retry from capture still starts a fresh game")


func revisit_wagon() -> void:
	await press_key(KEY_E)
	await press_key(KEY_RIGHT)
	await press_key(KEY_SPACE)
	await press_key(KEY_E)
	for x in [2,3,4,5]:
		await tap(Vector2(58+54*x,245))
	expect(game.hatch_overlay.platform.finished,"The optional document still requires physically reaching the wagon")


func signed_crossover() -> bool:
	var panel := Vector2i(5,11)
	var run = game.run
	var unlocked: bool = run.cell(panel)=="V"
	expect(unlocked and not run.walkable(panel),"A genuine wagon signature reveals an actual closed service panel on return")
	if not unlocked:
		return false
	var quiet_panel := OS.get_cmdline_user_args().has("quiet-cross")
	if not await travel(Vector2i(6,11),false):
		return false
	print("CROSS start ",run.player," guard=",run.enemy," beat=",run.enemy_clock)
	var at: Vector2 = game._at(Vector2(panel))
	if quiet_panel:
		var input := InputEventScreenTouch.new()
		input.index=0
		input.position=at+game._scene_offset()
		input.pressed=true
		root.push_input(input,true)
		await frames(37)
		input.pressed=false
		root.push_input(input,true)
	else:
		await tap(at)
	print("CROSS open ",run.player," guard=",run.enemy," event=",run.event," end=",run.end_state)
	expect(run.walkable(panel) and run.player==Vector2i(6,11) and run.event==("eased_door" if quiet_panel else "door"),"Hold and tap reuse distinct quiet and noisy panel actions without teleporting")
	for x in [5,4,3]:
		await tap(game._pad_point(Vector2i.LEFT))
		expect(run.player==Vector2i(x,11) and run.end_state.is_empty(),"Physically cross each of the three westward steps: "+str(x))
	expect(run.hiding(),"The crossover reaches the linen refuge without ending the attempt")
	return run.hiding()
