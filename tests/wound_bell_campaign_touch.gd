extends "res://tests/guest_ledger_touch.gd"

const BELL := Vector2i(4,13)
const HOLD_FRAMES := 37
var ring_position := Run.NONE

func test_title() -> String:
	return "Key, wound bell, ledger and Room 13 through touch"

func frames(count: int) -> void:
	for i in range(count):
		await process_frame
		if ring_position==Run.NONE and is_instance_valid(game) and game.run.level==1 and game.run.forced_sound and game.run.heard_target==BELL:
			ring_position = game.run.player

func hold_action() -> void:
	for pressed in [true,false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = game.ENTER + game._scene_offset()
		event.pressed = pressed
		root.push_input(event,true)
		if pressed:
			await frames(HOLD_FRAMES)

func open_route() -> bool:
	if not (await travel(Vector2i(3,14),false) and await travel(Vector2i(3,12),false) and await travel(Vector2i(4,12),false)):
		return false
	var visual: bool = game.has_method("bell_face")
	expect(visual,"The map must distinguish a wound bell from an exhausted bell")
	if visual:
		expect(game.bell_face(BELL)==0,"The idle bell is ready")
	await hold_action()
	expect(game.run.armed_bell==BELL and not game.run.forced_sound,"Holding winds the lobby bell instead of ringing")
	if visual:
		expect(game.bell_face(BELL)==1,"The map shows an armed bell before the sound")
	if not (await travel(Vector2i(3,12),false) and await travel(Vector2i(3,9),false) and await travel(Vector2i(4,9),false)):
		return false
	if visual:
		expect(game.bell_face(BELL)==1,"The armed state stays visible while moving away")
	await hold_action()
	expect(ring_position!=Run.NONE and game.run.dist(ring_position,BELL)>1,"The real ring happens only after the player has moved away")
	if visual:
		expect(game.bell_face(BELL)==2,"The map shows a spent bell only after ringing")
	return await travel(Vector2i(4,8),false) and await travel(Vector2i(4,7),false)

func after_evidence() -> void:
	await tap(Vector2(195,435))
	expect(game.run.level==2 and game.run.has_ledger and not game.run.started,"The actual report opens the closed wing without starting the patrol")
	if await travel(Vector2i(3,13),false) and await travel(Vector2i(3,9),false) and await reach("T"):
		expect(game.run.end_state=="room13","Following the register opens the room through the cover route")
		var pose: int = game.mirror_tile()
		await frames(39)
		expect(game.mirror_tile()!=pose,"The reflection moves without a tap")
		await exercise_room_light()

func exercise_room_light() -> void:
	var r = game.run
	var lamp := Vector2(280,369)
	var leave := Vector2(195,485)
	if not ("room_light_on" in game and "room_lighting" in game):
		expect(false,"The bedside lamp should respond in the actual portrait ending")
		await tap(leave)
		return
	var initial_clock: float = r.enemy_clock
	var body: Vector2i = r.player
	var reflection: int = game.mirror_tile()
	expect(game.room_light_on and game.room_lighting>.9,"Doing nothing keeps the original reveal lit")
	await tap(Vector2(195,371))
	expect(game.room_light_on,"The mirror and nearby frame are not an accidental switch")
	await tap(lamp)
	expect(not game.room_light_on,"A touch on the bedside lamp turns it off")
	await frames(19)
	expect(game.room_lighting==0.0,"The light settles without waiting on text or movement")
	expect(r.end_state=="room13" and r.player==body and r.enemy_clock==initial_clock and game.mirror_tile()==reflection,"The dark reflection stays independent and the completed run cannot move")
	game.notification(NOTIFICATION_APPLICATION_PAUSED)
	await frames(12)
	game.notification(NOTIFICATION_APPLICATION_RESUMED)
	expect(not game.room_light_on and game.room_lighting==0.0,"Backgrounding does not undo the optional choice")
	await tap(lamp)
	await frames(19)
	expect(game.room_light_on and game.room_lighting==1.0,"The same touch restores the light")
	await tap(lamp)
	await tap(leave)
	expect(game.room_light_on and game.room_lighting==1.0,"Leaving in darkness does not affect a fresh run")
