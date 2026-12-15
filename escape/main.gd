extends Control

const Run = preload("res://escape/escape_run.gd")
const Music = preload("res://game/music.gd")
const ART: Texture2D = preload("res://escape/hotel-tiles.png")
const DESIGN_SIZE := Vector2(390,844)
const MAP_CORNER := Vector2(0,102)
const TILE := 30.0
const DPAD_CENTER := Vector2(103,745)
const DPAD_STEP := 54.0
const DPAD_SIZE := Vector2(49,49)
const DPAD_TOUCH_SIZE := Vector2(66,66)
const ARROW_KEYS := {KEY_UP: Vector2i.UP, KEY_RIGHT: Vector2i.RIGHT, KEY_DOWN: Vector2i.DOWN, KEY_LEFT: Vector2i.LEFT}
const ENTER := Vector2(304,732)
const ACTION_LABEL_FONT := 15
const ACTION_HINT_FONT := 16
const ACTION_LABEL_BASELINE := 802.0
const ACTION_HINT_BASELINE := 827.0
const REPLAY := Rect2(85,457,220,58)
const FOLLOW := Rect2(85,417,220,35)
const ROOM_RETURN := Rect2(85,529,220,66)
const REPORT_FOLLOW := Rect2(85,417,220,66)
const REPORT_REPLAY := Rect2(85,495,220,66)
const LEDGER_CARD := Rect2(68,365,254,45)
const ROOM_GLASS := Rect2(152,325,86,96)
const HatchView = preload("res://escape/service_hatch/view.gd")
const ROOM_LAMP := Rect2(249,333,66,75)
const ROOM_PAPER_TOUCH := Rect2(72,347,74,70)
const AUDIT_YESTERDAY := Rect2(68,384,121,66)
const AUDIT_TODAY := Rect2(201,384,121,66)
const AUDIT_BACK := Rect2(99,470,192,66)
const AUDIT_PLATFORM := Rect2(86,542,218,66)
const FACE := Color("#d0d5b9")
const HONEY := Color("#f5cf82")
const WARM := Color("#e6a180")
const BLACK := Color("#111c23")
enum BellFace { READY, ARMED, SPENT }

# Fixtures inset into walls; floors are kept clear for thumb routing.
const WALL_ART := [
	{Vector2i(1,17):23,Vector2i(2,17):23,Vector2i(4,17):24,Vector2i(5,17):24,Vector2i(6,14):27,Vector2i(7,14):23,
	 Vector2i(8,14):23,Vector2i(3,12):26,Vector2i(3,11):26,Vector2i(6,13):27,Vector2i(0,7):24,Vector2i(5,1):27,
	 Vector2i(5,3):26,Vector2i(6,3):26,Vector2i(8,6):23,Vector2i(9,6):23,Vector2i(10,6):24},
	{Vector2i(0,1):27,Vector2i(1,2):27,Vector2i(2,2):24,Vector2i(8,1):24,Vector2i(9,1):24,Vector2i(7,3):26,
	 Vector2i(7,4):26,Vector2i(7,5):26,Vector2i(7,6):26,Vector2i(5,10):27,Vector2i(5,11):24,Vector2i(5,12):24,
	 Vector2i(8,11):27,Vector2i(9,11):27,Vector2i(12,9):23,Vector2i(12,10):23,Vector2i(12,11):23}
]
var run := Run.new()
var score := Music.new()
var view_player := Vector2.ZERO
var view_enemy := Vector2.ZERO
var previous_level := -1
var motion_clock := 0.0
var fingers: Dictionary = {}
const MOUSE_DOOR_POINTER := -1
const NO_DOOR_POINTER := -2
const KEYBOARD_DOOR_POINTER := -3
var door_finger := NO_DOOR_POINTER
var door_map_target := Run.NONE
var replay_finger := NO_DOOR_POINTER
var replay_serial := -1
var last_touch_msec := -999
var pressed_direction := Vector2i.ZERO
var step_flash := 0.0
var notice := ""
var notice_for := 0.0
var seen_event := -1
var reveal_age := 0.0
var report_focus := -1
enum Receipt { NONE, SMUDGED, READABLE }
var room_receipt := Receipt.NONE
var room_audit_open := false
var room_dispatch := false
var platform_tag := false
var platform_evidence := 0
var room_audit_note := ""
var hatch_overlay
var room_light_on := true
const GLASS_GLARE := .42
var room_glare_left := 0.0
var room_imprint_examined := false
var room_lighting := 1.0
var use_hint := true
var quiet := false
var audio_ready := false
const BACKGROUNDED := 1
const WINDOW_UNFOCUSED := 2
const APP_UNFOCUSED := 4
var suspension := 0
var chime := AudioStreamPlayer.new()
var bell_sample: AudioStreamWAV
var latch_sample: AudioStreamWAV
const StepFoley = preload("res://escape/step_foley.gd")
const STEP_VOLUME_DB := -12.0
const ECHO_SPACE := .14
var step_player := AudioStreamPlayer.new()
var echo_mix_left := 0.0
var step_samples: Dictionary = {}
const DoorFoley = preload("res://escape/door_foley.gd")
var door_player := AudioStreamPlayer.new()
var door_samples: Dictionary = {}
var footstep_samples: Dictionary[int, AudioStreamWAV] = {}
var heartbeat := AudioStreamPlayer.new()
var heartbeat_wait := 0.0
var heartbeat_level := 0
var echo_cell := Run.NONE
var echo_for := 0.0
var listen_response := 0.0
var last_enemy_cell := Run.NONE
var portraits: Font = ThemeDB.fallback_font

# Render the room to a native-size texture only when a visible tile changes.
var underlay := SubViewport.new()
var surface := Node2D.new()
var last_surface: Array = []

const CHECKPOINTS := ["new", "key", "lobby", "powered", "escaped", "ledger", "ledger-powered", "report", "wing", "room", "street"]
var cloud_save := false
var cloud_rank := 0

func _checkpoint() -> Dictionary:
	if run.end_state == "caught":
		return {}
	var phase := "new"
	match run.level:
		0: phase = "key" if run.has_key else "new"
		1:
			phase = ("ledger-powered" if run.power else "ledger") if run.has_ledger else ("powered" if run.power else "lobby")
			if run.end_state == "escaped":
				phase = "report" if run.has_ledger else "escaped"
		2:
			phase = "wing"
			if run.end_state == "room13" or run.returning_to_street:
				phase = "room"
			if run.end_state == "left":
				phase = "street"
	return {"phase":phase,"receipt":room_receipt,"dispatch":room_dispatch,"tag":platform_tag,"wagon":platform_evidence,"quiet":quiet}

func _checkpoint_rank(d: Dictionary) -> int:
	return CHECKPOINTS.find(d.phase)*100+int(d.receipt)*12+int(d.dispatch)*6+int(d.tag)*3+int(d.wagon)

func _valid_checkpoint_grade(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value <= 2 and value == int(value)

func _restore_checkpoint(raw: String) -> bool:
	if raw.length()>4096:
		return false
	var record: Variant = JSON.parse_string(raw)
	if not record is Dictionary or record.get("version") is bool or record.get("version") != 1 or not record.get("data") is Dictionary:
		return false
	var d: Dictionary = record.data
	var phase: Variant = d.get("phase")
	var receipt: Variant = d.get("receipt")
	var wagon: Variant = d.get("wagon")
	var dispatch: Variant = d.get("dispatch")
	var tag: Variant = d.get("tag")
	var muted: Variant = d.get("quiet")
	if not phase is String or phase not in CHECKPOINTS or not dispatch is bool or not tag is bool or not muted is bool:
		return false
	if not _valid_checkpoint_grade(receipt) or not _valid_checkpoint_grade(wagon):
		return false
	if (dispatch and receipt!=2) or (tag and not dispatch) or (wagon>0 and not tag) or (receipt>0 and phase not in ["room","street"]):
		return false
	var next := Run.new()
	if phase not in ["new","key"]:
		next._load_floor(2 if phase in ["wing","room","street"] else 1)
	next.has_key = phase != "new"
	next.has_ledger = phase in ["ledger","ledger-powered","report","wing","room","street"]
	next.power = phase in ["powered","ledger-powered","escaped","report"]
	if phase in ["escaped","report"]:
		next.end_state = "escaped"
	elif phase == "room":
		next.player = next.marker("T") + Vector2i.DOWN
		next.end_state = "room13"
	elif phase == "street":
		next.end_state = "left"
	run = next
	room_receipt = int(receipt)
	room_dispatch = dispatch
	platform_tag = tag
	platform_evidence = int(wagon)
	quiet = muted
	score.set_enabled(not quiet)
	cloud_rank = _checkpoint_rank(d)
	return true

func _init_cloud_checkpoint() -> void:
	if not OS.has_feature("web") or JavaScriptBridge.eval("typeof window.gherkinSave",true)!="function":
		return
	var window := JavaScriptBridge.get_interface("window")
	if window == null:
		return
	var raw: Variant = window.GherkinSaveState
	if not raw is String or (raw != "" and not _restore_checkpoint(raw)):
		window.gherkinIncompatible()
		return
	cloud_save = true

func _save_checkpoint() -> void:
	var d := _checkpoint()
	if d.is_empty():
		return
	var rank := _checkpoint_rank(d)
	if rank <= cloud_rank:
		return
	cloud_rank = rank
	JavaScriptBridge.get_interface("window").gherkinSave(JSON.stringify({"version":1,"data":d}))

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(score)
	add_child(chime)
	add_child(door_player)
	add_child(step_player)
	step_player.volume_db = STEP_VOLUME_DB
	door_player.volume_db = -12.0
	add_child(heartbeat)
	underlay.name = "FloorCache"
	underlay.disable_3d = true
	underlay.gui_disable_input = true
	underlay.world_2d = World2D.new()
	underlay.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(underlay)
	surface.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	underlay.add_child(surface)
	surface.draw.connect(_draw_underlay)
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	_init_cloud_checkpoint()
	_follow_floor()
	_refresh_underlay()
	queue_redraw()

func _follow_floor() -> void:
	listen_response = 0.0
	notice = ""
	notice_for = 0.0
	report_focus = -1
	view_player = Vector2(run.player)
	view_enemy = Vector2(run.enemy)
	last_enemy_cell = run.enemy
	step_player.stop()
	_clear_echo_mix()
	previous_level = run.level
	echo_for = 0.0
	echo_cell = Run.NONE
	if audio_ready:
		score.switch_to("desk" if run.level==0 else "midnight")
	step_flash = 0.0

func _process(dt: float) -> void:
	if hatch_overlay!=null:
		var offset := _scene_offset()
		if hatch_overlay.position!=offset:
			hatch_overlay.position = offset
			hatch_overlay.queue_redraw()
	if suspension!=0:
		return
	if echo_mix_left>0.0:
		echo_mix_left = maxf(0.0,echo_mix_left-dt)
		step_player.volume_db = STEP_VOLUME_DB-8.0*smoothstep(0.0,.085,echo_mix_left)
	var before_player := view_player
	var before_enemy := view_enemy
	var last_cell := last_enemy_cell
	var before_echo := echo_for
	var before_listen := listen_response
	listen_response = maxf(0.0,listen_response-dt)
	var before_notice := notice_for > 0.0
	var before_step := step_flash > 0.0
	var before_noise := run.noise_time > 0.0
	var before_watch := run.visible_watch
	var before_end := run.end_state
	var before_ledger := run.ledger_time
	var before_easing := run.easing_left
	var before_bell := run.bell_left
	var before_reveal := reveal_age
	var before_room_light := room_lighting
	var before_glare := room_glare_left
	room_glare_left = maxf(room_glare_left-dt,0.0)
	motion_clock += dt
	notice_for = maxf(0,notice_for-dt)
	step_flash = maxf(0.0,step_flash-dt)
	run.tick(minf(dt,.10))
	if run.level != previous_level:
		_follow_floor()
	else:
		echo_for = maxf(0.0,echo_for-dt)
		if not run.end_state.is_empty() or run.player_sees_watcher():
			echo_for = 0.0
		elif last_cell!=run.enemy:
			var opening := run.watcher_echo(run.enemy)
			if opening!=Run.NONE:
				echo_cell = opening
				echo_for = .40
				if audio_ready and not quiet and not chime.playing:
					# Brief gain priority, not a louder guard or a larger hearing radius.
					echo_mix_left = ECHO_SPACE
					step_player.volume_db = STEP_VOLUME_DB-8.0
					chime.stream = _watcher_step_clip(opening)
					chime.pitch_scale = 1.0
					chime.volume_db = -18.0
					if DisplayServer.get_name()!="headless":
						chime.play()
		var settle := 1.0-exp(-dt*21.0)
		var player_target := Vector2(run.player)
		var enemy_target := Vector2(run.enemy)
		view_player = player_target if view_player.distance_squared_to(player_target)<.000001 else view_player.lerp(player_target,settle)
		view_enemy = enemy_target if view_enemy.distance_squared_to(enemy_target)<.000001 else view_enemy.lerp(enemy_target,1.0-exp(-dt*13.0))
	last_enemy_cell = run.enemy
	var changed := seen_event!=run.serial
	if changed:
		seen_event = run.serial
		_event(run.event)
	_update_heartbeat(minf(dt,.10))
	if run.end_state=="room13":
		reveal_age = minf(1.05,reveal_age+dt)
		room_lighting = move_toward(room_lighting,1.0 if room_light_on else 0.0,dt*7.0)
	if changed and cloud_save:
		_save_checkpoint()
	_refresh_underlay()
	if before_echo!=echo_for or before_listen!=listen_response or before_reveal!=reveal_age or before_room_light!=room_lighting or before_glare!=room_glare_left or changed or before_player!=view_player or before_enemy!=view_enemy or before_step!=(step_flash>0.0) or before_notice!=(notice_for>0.0) or before_noise or run.noise_time>0.0 or before_watch!=run.visible_watch or before_end!=run.end_state or before_ledger!=run.ledger_time or before_easing!=run.easing_left or before_bell!=run.bell_left:
		queue_redraw()

func _on_viewport_size_changed() -> void:
	# Relayout moves the hit areas even if the platform never cancels the pointer.
	replay_finger = NO_DOOR_POINTER
	if door_finger not in [NO_DOOR_POINTER,KEYBOARD_DOOR_POINTER]:
		_cancel_door_touch()
	_refresh_underlay()

func _refresh_underlay() -> void:
	var logical := get_viewport_rect().size
	if logical.x<=0.0 or logical.y<=0.0:
		return
	# Canvas units can be downscaled on a short handset. The cached layer is
	# rendered at framebuffer resolution, not baked into a fixed 390×844 image.
	var physical := Vector2i(get_viewport().get_texture().get_size())
	if physical.x<=0 or physical.y<=0:
		physical = Vector2i(logical)
	var enemy_decoration: Vector2i = run.enemy if run.cell(run.enemy)=="." and posmod(run.enemy.x*17+run.enemy.y*11,23)==0 else Run.NONE
	var stamp := [logical,physical,run.level,run.player,run.has_key,run.has_ledger,run.power,run.doors.hash(),run.spent_bells.hash(),run.armed_bell,enemy_decoration]
	if stamp==last_surface:
		return
	last_surface = stamp
	if underlay.size != physical:
		underlay.size = physical
	surface.queue_redraw()
	underlay.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()

func _from_screen(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x-MAP_CORNER.x)/TILE),floori((p.y-MAP_CORNER.y)/TILE))

func _pad_point(direction: Vector2i) -> Vector2:
	return DPAD_CENTER+Vector2(direction)*DPAD_STEP

func _pad_hit(at: Vector2) -> Vector2i:
	var closest := Vector2i.ZERO
	var distance := INF
	for direction: Vector2i in Run.DIRECTIONS:
		var center := _pad_point(direction)
		if not Rect2(center-DPAD_TOUCH_SIZE*.5,DPAD_TOUCH_SIZE).has_point(at):
			continue
		var candidate := center.distance_squared_to(at)
		# A touch between two arrows must not guess when they are equally close.
		if is_equal_approx(candidate,distance):
			closest = Vector2i.ZERO
		elif candidate<distance:
			distance = candidate
			closest = direction
	return closest

func _step(direction: Vector2i) -> void:
	listen_response = 0.0
	_enable_audio()
	pressed_direction = direction
	step_flash = .11
	var moved := run.walk(direction)
	if moved:
		echo_for = 0.0
	if moved and run.end_state.is_empty() and not quiet:
		var soft := run.soft_floor(run.player)
		if not step_samples.has(soft):
			step_samples[soft] = StepFoley.clip(soft)
		step_player.stream = step_samples[soft]
		if DisplayServer.get_name()!="headless":
			step_player.play()
	queue_redraw()

func _unwind_input() -> void:
	replay_finger = NO_DOOR_POINTER
	door_finger = NO_DOOR_POINTER
	door_map_target = Run.NONE
	run.cancel_easing_door()
	fingers.clear()
	step_flash = 0.0

func _input(e: InputEvent) -> void:
	if hatch_overlay!=null:
		if suspension==0 and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode==KEY_M:
			_toggle_sound()
			get_viewport().set_input_as_handled()
		return
	# Godot can emit its compatibility mouse press before its physical touch on Web.
	if suspension!=0 or e.device==InputEvent.DEVICE_ID_EMULATION:
		return
	if e is InputEventKey and not e.echo and e.physical_keycode==KEY_SPACE:
		if e.pressed and e.shift_pressed and run.end_state.is_empty():
			if door_finger==NO_DOOR_POINTER and _begin_deliberate_action(run.nearby(),true):
				door_finger = KEYBOARD_DOOR_POINTER
			get_viewport().set_input_as_handled()
			return
		if not e.pressed and door_finger==KEYBOARD_DOOR_POINTER:
			_cancel_door_touch()
			get_viewport().set_input_as_handled()
			return
	if e is InputEventKey and not e.echo and e.pressed:
		if room_audit_open:
			match e.physical_keycode:
				KEY_ESCAPE, KEY_F: _toggle_room_audit()
				KEY_1: _match_room_slot(true)
				KEY_2: _match_room_slot(false)
				KEY_E: _follow_dispatch()
				KEY_M: _toggle_sound()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode==KEY_ESCAPE and _return_from_room():
			get_viewport().set_input_as_handled()
		elif e.physical_keycode==KEY_F and room_receipt_card().has_area():
			_toggle_room_audit()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode in ARROW_KEYS:
			if run.end_state.is_empty():
				_step(ARROW_KEYS[e.physical_keycode])
			elif e.physical_keycode==KEY_UP and run.end_state=="room13":
				_examine_room_glass()
			elif e.physical_keycode in [KEY_UP,KEY_DOWN] and report_evidence_card().has_area():
				report_focus = 1 if e.physical_keycode==KEY_DOWN else 0
				queue_redraw()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode in [KEY_SPACE,KEY_ENTER]:
			_enable_audio()
			if e.physical_keycode==KEY_SPACE and run.end_state=="room13":
				_toggle_room_light()
			else:
				_use()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode==KEY_E and room_imprint_visible():
			_open_hatch()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode == KEY_M:
			_toggle_sound()
			get_viewport().set_input_as_handled()
	elif e is InputEventScreenTouch:
		last_touch_msec = Time.get_ticks_msec()
		if e.pressed and not e.is_canceled():
			if not fingers.has(e.index):
				fingers[e.index] = true
				if not room_audit_open or fingers.size()==1:
					_pointer_down(e.position,e.index)
		else:
			_finish_replay_touch(e.position,e.index,e.is_canceled())
			_finish_door_touch(e.position,e.index,e.is_canceled())
			fingers.erase(e.index)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		last_touch_msec = Time.get_ticks_msec()
		if e.index==door_finger and not _over_door_gesture(e.position):
			_cancel_door_touch()
		if e.index==replay_finger and not _over_earned_replay(e.position):
			replay_finger = NO_DOOR_POINTER
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and Time.get_ticks_msec()-last_touch_msec>200:
		if e.pressed:
			_pointer_down(e.position,MOUSE_DOOR_POINTER)
		else:
			_finish_replay_touch(e.position,MOUSE_DOOR_POINTER)
			_finish_door_touch(e.position,MOUSE_DOOR_POINTER)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion:
		if door_finger==MOUSE_DOOR_POINTER and not _over_door_gesture(e.position):
			_cancel_door_touch()
		if replay_finger==MOUSE_DOOR_POINTER and not _over_earned_replay(e.position):
			replay_finger = NO_DOOR_POINTER

func _over_earned_replay(at: Vector2) -> bool:
	return not room_audit_open and run.has_ledger and run.end_state in ["escaped","left","room13"] and replay_target().has_point(at-_scene_offset())

func _pointer_down(at: Vector2,who: int) -> void:
	if _over_earned_replay(at):
		if replay_finger==NO_DOOR_POINTER:
			replay_finger = who
			replay_serial = run.serial
	elif not _door_touch_down(at,who):
		_press(at)

func _finish_replay_touch(at: Vector2,who: int,canceled := false) -> void:
	if replay_finger!=who:
		return
	replay_finger = NO_DOOR_POINTER
	# A release belongs only to the same result and the same original pointer.
	if not canceled and run.serial==replay_serial and _over_earned_replay(at):
		_press(at)

func _over_action(at: Vector2) -> bool:
	return (at-_scene_offset()).distance_to(ENTER)<61.0

func _over_door_gesture(at: Vector2) -> bool:
	return _over_action(at) if door_map_target==Run.NONE else _from_screen(at-_scene_offset())==door_map_target

func _door_touch_down(at: Vector2,who: int) -> bool:
	var button := _over_action(at)
	var tile := _from_screen(at-_scene_offset())
	var map_bell := not button and run.can_wind_bell(tile)
	if not button and (not run.end_state.is_empty() or run.dist(run.player,tile)>1 or (not map_bell and run.action_at(tile) not in ["door","ledger"])):
		return false
	if door_finger!=NO_DOOR_POINTER:
		return true
	var target := run.nearby() if button else tile
	if not _begin_deliberate_action(target,button or map_bell):
		return false
	door_finger = who
	door_map_target = Run.NONE if button else tile
	return true

func _begin_deliberate_action(target: Vector2i,can_wind: bool) -> bool:
	if not run.begin_easing_door(target) and not (can_wind and run.begin_winding_bell(target)) and not run.begin_quiet_search(target):
		return false
	_enable_audio()
	return true

func _finish_door_touch(at: Vector2,who: int,canceled := false) -> void:
	if who!=door_finger:
		return
	var target := run.easing_door
	var inside := _over_door_gesture(at)
	var abandon_search := run.quiet_search_held()
	_cancel_door_touch()
	if target!=Run.NONE and not canceled and inside and not abandon_search:
		run.interact(target)

func _cancel_door_touch() -> void:
	door_finger = NO_DOOR_POINTER
	door_map_target = Run.NONE
	run.cancel_easing_door()
	queue_redraw()

func _scene_offset() -> Vector2:
	return (get_viewport_rect().size-DESIGN_SIZE)*.5

func _press(at: Vector2) -> void:
	at -= _scene_offset()
	_enable_audio()
	if Rect2(329,39,48,48).has_point(at):
		_toggle_sound()
		return
	if room_audit_open:
		if AUDIT_BACK.has_point(at):
			_toggle_room_audit()
		elif AUDIT_PLATFORM.has_point(at):
			_follow_dispatch()
		elif AUDIT_YESTERDAY.has_point(at) or AUDIT_TODAY.has_point(at):
			_match_room_slot(AUDIT_YESTERDAY.has_point(at))
		return
	if not run.end_state.is_empty():
		if FOLLOW.has_point(at) and room_imprint_visible():
			_open_hatch()
			return
		if report_follow_target().has_point(at) and _follow_report():
			return
		elif ROOM_RETURN.has_point(at) and _return_from_room():
			return
		elif replay_target().has_point(at):
			_retry()
		elif run.end_state=="room13" and ROOM_LAMP.has_point(at):
			_toggle_room_light()
		elif run.end_state=="room13" and ROOM_GLASS.has_point(at):
			_examine_room_glass()
		elif room_receipt_card().has_area() and ROOM_PAPER_TOUCH.has_point(at):
			_toggle_room_audit()
		return
	var arrow := _pad_hit(at)
	if arrow!=Vector2i.ZERO:
		_step(arrow)
		return
	if at.distance_to(ENTER)<61.0:
		_use()
	elif Rect2(MAP_CORNER,Vector2(13*TILE,18*TILE)).has_point(at):
		_touch_tile(_from_screen(at))

func _follow_report() -> bool:
	if not run.follow_ledger():
		return false
	_follow_floor()
	queue_redraw()
	return true

func _return_from_room() -> bool:
	if room_audit_open or not run.return_from_room(platform_evidence==2):
		return false
	queue_redraw()
	return true

func _use() -> void:
	if not run.end_state.is_empty():
		if report_focus!=1 and _follow_report():
			return
		_retry()
		return
	var candidate := run.nearby()
	if candidate!=Run.NONE:
		run.interact(candidate)

func _action_focus() -> Vector2i:
	return run.easing_door if run.easing_door!=Run.NONE else run.nearby()

func _can_tap_action(at: Vector2i) -> bool:
	var adjacent := run.dist(run.player,at)
	var action := run.action_at(at)
	# An open door is a route first; the action button can still close it.
	return adjacent<=1 and not action.is_empty() and action!="shut" and (action!="listen" or adjacent==0)

func alternate_touch_actions(primary: Vector2i) -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	if primary==Run.NONE or not run.end_state.is_empty():
		return targets
	for direction: Vector2i in [Vector2i.ZERO,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]:
		var at: Vector2i = run.player+direction
		if at!=primary and _can_tap_action(at):
			targets.append(at)
	return targets

func _touch_tile(at: Vector2i) -> void:
	# Map taps can act or take one local step, never queue movement off-screen.
	if _can_tap_action(at):
		run.interact(at)
	elif run.dist(run.player,at)==1:
		_step(at-run.player)

func _retry() -> void:
	replay_finger = NO_DOOR_POINTER
	run = Run.new()
	room_receipt = Receipt.NONE
	room_audit_open = false
	room_dispatch = false
	platform_tag = false
	platform_evidence = 0
	room_audit_note = ""
	door_player.stop()
	reveal_age = 0.0
	room_light_on = true
	room_glare_left = 0.0
	room_imprint_examined = false
	room_lighting = 1.0
	_stop_heartbeat()
	# Keep claimed touch IDs until release, even across a new run.
	step_flash = 0.0
	_follow_floor()
	queue_redraw()

func _event(key: String) -> void:
	use_hint = not run.started
	match key:
		"listen": listen_response = .46
		"key": _say("Llave de servicio",1.3)
		"bell","emergency_power":
			var emergency := key=="emergency_power"
			_say("Persiana abierta · demasiado ruido" if emergency else "Alguien ha oído el timbre",1.7 if emergency else 1.4)
			if not quiet and DisplayServer.get_name()!="headless":
				if not bell_sample:
					bell_sample = _bell_sound()
				chime.stream = bell_sample
				chime.pitch_scale = .65 if emergency else 1.0
				chime.volume_db = -6.0 if emergency else -9.0
				chime.play()
		"ledger_open":
			if not quiet and DisplayServer.get_name()!="headless":
				if not latch_sample:
					latch_sample = _latch_sound()
				chime.stream = latch_sample
				chime.pitch_scale = 1.0
				chime.volume_db = -12.0
				chime.play()
		"door","eased_door","door_close":
			if not quiet and audio_ready and DisplayServer.get_name()!="headless":
				if not door_samples.has(key):
					door_samples[key]=DoorFoley.clip(key)
				door_player.stream=door_samples[key]
				door_player.play()
		"ledger": _say("Registro guardado",1.3)
		"return_from_room": score.switch_to("midnight")
		"power": _say("Se levanta la persiana",1.5)
		"locked": _say("Falta la llave" if run.level==0 else "Falta corriente",1.4)
		"escaped","caught","room13","left":
			score.switch_to("" if key=="caught" else "report")
			step_flash = 0.0

func _say(what: String,seconds: float) -> void:
	notice = what
	notice_for = seconds

func _enable_audio() -> void:
	if audio_ready:
		return
	audio_ready = true
	score.switch_to("desk" if run.level==0 else "midnight")

func _toggle_sound() -> void:
	quiet = not quiet
	if hatch_overlay!=null:
		hatch_overlay.quiet = quiet
	queue_redraw()
	score.set_enabled(not quiet)
	if quiet:
		door_player.stop()
		step_player.stop()
		_clear_echo_mix()
		chime.stop()
		_stop_heartbeat()

func _clear_echo_mix() -> void:
	echo_mix_left = 0.0
	step_player.volume_db = STEP_VOLUME_DB

func tension_level() -> int:
	if not run.end_state.is_empty() or run.hiding():
		return 0
	if run.visible_watch:
		return 2
	for cell: Vector2i in watcher_hint_tiles():
		if run.dist(cell,run.player)==1:
			return 1
	return 0

func _stop_heartbeat() -> void:
	heartbeat.stop()
	heartbeat_wait = 0.0
	heartbeat_level = 0

func _update_heartbeat(dt: float) -> void:
	var level := tension_level() if audio_ready and not quiet else 0
	if level==0:
		if heartbeat_level>0:
			_stop_heartbeat()
		return
	if level!=heartbeat_level:
		heartbeat_wait = 0.0
	heartbeat_level = level
	heartbeat_wait -= dt
	if heartbeat_wait>0.0:
		return
	if not heartbeat.stream:
		heartbeat.stream = _heartbeat_sound()
	heartbeat_wait = 1.18 if level==1 else .63
	heartbeat.volume_db = -23.0 if level==1 else -16.0
	if DisplayServer.get_name()!="headless":
		heartbeat.play()

func _heartbeat_sound() -> AudioStreamWAV:
	const RATE := 14000
	var pcm := PackedByteArray()
	pcm.resize(RATE*2/4)
	for i in range(pcm.size()/2):
		var time := float(i)/RATE
		var double := time>=.148
		var t := time-.148 if double else time
		var envelope := minf(1.0,230.0*t)*exp(-47.0*t)*(0.58 if double else 1.0)
		var pulse := sin(TAU*(80.0-75.0*t)*t)+.67*sin(TAU*166.0*t)
		pcm.encode_s16(i*2,roundi(pulse*envelope*7300.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = pcm
	return clip

func _bell_sound() -> AudioStreamWAV:
	var pcm := PackedByteArray()
	var rate := 14000
	pcm.resize(12000)
	for i in range(6000):
		var time := float(i)/rate
		var strength := minf(1.0,240.0*time)*exp(-9.0*time)
		var tone := sin(TAU*560.0*time)+.45*sin(TAU*902.0*time)+.24*sin(TAU*1659.0*time)
		pcm.encode_s16(i*2,roundi(tone*strength*10400.0))
	var player := AudioStreamWAV.new()
	player.format = AudioStreamWAV.FORMAT_16_BITS
	player.mix_rate = rate
	player.data = pcm
	return player

func _watcher_step_clip(opening: Vector2i) -> AudioStreamWAV:
	# Stereo follows the corridor mouth already shown by the mute cue, never
	# the hidden watcher's actual position. Vertical mouths stay centered.
	var side := signi(opening.x-run.player.x)
	if not footstep_samples.has(side):
		footstep_samples[side] = _step_sound(side)
	return footstep_samples[side]

func _step_sound(side: int = 0) -> AudioStreamWAV:
	const RATE := 14000
	var pcm := PackedByteArray()
	var channels := 1 if side==0 else 2
	pcm.resize(1800*channels*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var filtered := 0.0
	for i in range(1800):
		var t := float(i)/RATE
		filtered = lerpf(filtered,rng.randf_range(-1.0,1.0),.18)
		var heel := (sin(TAU*(110.0-75.0*t)*t)+.64*filtered)*minf(1.0,t*390.0)*exp(-45.0*t)
		var at := i*channels*2
		pcm.encode_s16(at,roundi(heel*(3150.0 if side>0 else 5900.0)))
		if channels==2:
			pcm.encode_s16(at+2,roundi(heel*(3150.0 if side<0 else 5900.0)))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.stereo = channels==2
	clip.data = pcm
	return clip

func _latch_sound() -> AudioStreamWAV:
	var rate := 14000
	var pcm := PackedByteArray()
	pcm.resize(2800)
	for i in range(1400):
		var t := float(i)/rate
		var knock := (sin(TAU*124.0*t)+.48*sin(TAU*437.0*t))*exp(-55.0*t)
		pcm.encode_s16(i*2,roundi(knock*9400.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = rate
	clip.data = pcm
	return clip

func _notification(what: int) -> void:
	var previous := suspension
	match what:
		NOTIFICATION_APPLICATION_PAUSED: suspension |= BACKGROUNDED
		NOTIFICATION_APPLICATION_RESUMED: suspension &= ~BACKGROUNDED
		NOTIFICATION_WM_WINDOW_FOCUS_OUT: suspension |= WINDOW_UNFOCUSED
		NOTIFICATION_WM_WINDOW_FOCUS_IN: suspension &= ~WINDOW_UNFOCUSED
		NOTIFICATION_APPLICATION_FOCUS_OUT: suspension |= APP_UNFOCUSED
		NOTIFICATION_APPLICATION_FOCUS_IN: suspension &= ~APP_UNFOCUSED
		_: return
	if hatch_overlay!=null:
		hatch_overlay.controls_enabled = suspension==0
	if previous==0 and suspension!=0:
		_unwind_input()
		_stop_heartbeat()
		if audio_ready:
			door_player.stop()
			step_player.stop()
			_clear_echo_mix()
			chime.stop()
			score.set_enabled(false)
	elif previous!=0 and suspension==0 and audio_ready:
		score.set_enabled(not quiet)

func _at(at: Vector2) -> Vector2:
	return MAP_CORNER+(at+Vector2(.5,.5))*TILE

func _tile(index: int,position: Vector2,size_ := Vector2(TILE,TILE),tint := Color.WHITE,painter: CanvasItem = null) -> void:
	var src := Rect2(Vector2(float(index%8)*16.0,float(index>>3)*16.0),Vector2(16,16))
	(self if not painter else painter).draw_texture_rect_region(ART,Rect2(position,size_),src,tint)

func _copy(contents: String,position: Vector2,size_: int,tint: Color) -> void:
	draw_string(portraits,position,contents,HORIZONTAL_ALIGNMENT_LEFT,-1,size_,tint)

func _center(contents: String,position: Vector2,size_: int,tint: Color) -> void:
	var width := portraits.get_string_size(contents,HORIZONTAL_ALIGNMENT_LEFT,-1,size_).x
	_copy(contents,position-Vector2(width*.5,0),size_,tint)

func _glow_color(cell: Vector2i,lit: bool) -> Color:
	var length := Vector2(cell-run.player).length()
	var step := lerpf(.55,1.04,1.0-smoothstep(1.5,10.5,length))
	var warmth := Color(1.10,1.03,.82) if lit else (Color(.79,.98,1.04) if run.level==0 else Color(.96,.92,.92))
	return Color(warmth.r*step,warmth.g*step,warmth.b*step)

func _room() -> void:
	for y in range(18):
		for x in range(13):
			var at := Vector2i(x,y)
			var pos := MAP_CORNER+Vector2(at)*TILE
			var kind := run.cell(at)
			var code := (x*7+y*41)%4
			var light := run.is_lit(at)
			var shade := _glow_color(at,light)
			if kind=="#":
				if run.level==2 and not _wing_edge(at):
					surface.draw_rect(Rect2(pos,Vector2(TILE,TILE)),Color("#101b22"))
					continue
				_tile(6+(x*3+y*5)%3,pos,Vector2(TILE,TILE),shade,surface)
				var edge := Color("#739181") if light else Color("#4c6b68")
				if run.cell(at+Vector2i.DOWN)!="#":
					surface.draw_rect(Rect2(pos+Vector2(0,TILE-3),Vector2(TILE,2)),edge)
				if run.cell(at+Vector2i.RIGHT)!="#":
					surface.draw_rect(Rect2(pos+Vector2(TILE-3,0),Vector2(2,TILE)),edge.darkened(.17))
				if run.level<WALL_ART.size() and WALL_ART[run.level].has(at):
					_tile(WALL_ART[run.level][at],pos,Vector2(TILE,TILE),shade.lightened(.13),surface)
				continue
			var floor_code := code
			if run.level==0:
				if at.y>=12 and at.x<=5:
					floor_code = 30 if (x+y*5)%4==0 else 5
				elif at.y>=6 and at.x>=7 and code==2:
					floor_code = 30
			elif (at.y<=5 and at.x<=6) or (at.y>=11 and at.x<=4):
				floor_code = 28+(x+y)%2
			if run.level==2 and at.y<=8:
				floor_code = 28+(x+y)%2
			if kind=="C":
				floor_code = 4
			_tile(floor_code,pos,Vector2(TILE,TILE),shade,surface)
			if kind=="C":
				_rug(at,pos,shade)
			match kind:
				"+":
					_tile(10 if run.doors.has(at) else 9,pos,Vector2(TILE,TILE),shade.lightened(.13),surface)
				"V": _draw_slide_panel(pos,shade,run.doors.has(at))
				"H": _tile(11,pos,Vector2(TILE,TILE),shade.lightened(.12),surface)
				"L":
					for radius: float in [27.0,23.0,19.0,15.0]:
						surface.draw_circle(_at(Vector2(at)),radius,Color("#fbc97513"))
					_tile(12,pos,Vector2(TILE,TILE),Color.WHITE,surface)
				"K":
					if not run.has_key:
						_tile(13,pos,Vector2(TILE,TILE),Color.WHITE,surface)
				"B": _bell_glyph(surface,_at(Vector2(at)),bell_face(at),1.0)
				"P","F":
					_power_symbol(surface,_at(Vector2(at)),panel_marker(at),1.0)
				"R":
					surface.draw_rect(Rect2(pos+Vector2(4,5),Vector2(22,20)),Color("#304246"))
					if not run.has_ledger:
						_ledger_glyph(surface,pos+Vector2(8,7),.85)
				"T":
					_tile(9,pos,Vector2(TILE,TILE),HONEY,surface)
					surface.draw_rect(Rect2(pos+Vector2(7,3),Vector2(16,12)),Color("#111c23"))
					surface.draw_string(portraits,pos+Vector2(9,13),"13",HORIZONTAL_ALIGNMENT_LEFT,-1,10,HONEY)
				"Q": _tile(15,pos,Vector2(TILE,TILE),FACE,surface)
				"D","E":
					_draw_exit(at,pos,shade)
				".":
					if (x*17+y*11)%23==0 and at!=run.player and at!=run.enemy:
						_tile(31 if run.level==0 and at.y>7 else 25,pos,Vector2(TILE,TILE),shade,surface)

func bell_face(cell: Vector2i) -> BellFace:
	if cell==run.armed_bell:
		return BellFace.ARMED
	return BellFace.SPENT if run.spent_bells.has(cell) else BellFace.READY

func _bell_glyph(painter: CanvasItem, at: Vector2, state: BellFace, scale_: float) -> void:
	var brass := Color("#d9aa65")
	if state==BellFace.SPENT:
		brass = Color("#706e5e")
	elif state==BellFace.ARMED:
		brass = HONEY
	# A low counter bell: square striker, stepped dome and wide felt foot.
	var silhouette := PackedVector2Array([Vector2(-11,7),Vector2(-11,2),Vector2(-8,2),
		Vector2(-8,-2),Vector2(-5,-6),Vector2(-3,-6),Vector2(-3,-10),Vector2(3,-10),
		Vector2(3,-6),Vector2(5,-6),Vector2(8,-2),Vector2(8,2),Vector2(11,2),Vector2(11,7)])
	for i in range(silhouette.size()):
		silhouette[i] = at+silhouette[i]*scale_
	painter.draw_colored_polygon(silhouette,Color("#1a2429"))
	for bar: Rect2 in [Rect2(-2,-9,4,3),Rect2(-4,-5,8,2),Rect2(-6,-3,12,2),Rect2(-8,-1,16,4),Rect2(-10,3,20,2)]:
		painter.draw_rect(Rect2(at+bar.position*scale_,bar.size*scale_),brass)
	painter.draw_rect(Rect2(at+Vector2(-5,-3)*scale_,Vector2(4,1)*scale_),brass.lightened(.32))
	painter.draw_rect(Rect2(at+Vector2(-9,5)*scale_,Vector2(18,1)*scale_),brass.darkened(.44))

func panel_marker(cell: Vector2i) -> String:
	var kind := run.cell(cell)
	if kind not in ["P","F"]:
		return ""
	return "powered" if run.power else ("warning" if kind=="F" else "breaker")

func _power_symbol(painter: CanvasItem, at: Vector2, symbol: String, scale_: float) -> void:
	var ink := Color("#202c31")
	var face := Color("#e8a277") if symbol=="warning" else (Color("#b2d8af") if symbol=="powered" else HONEY)
	var housing := Rect2(at-Vector2(10,11)*scale_,Vector2(20,22)*scale_)
	painter.draw_rect(Rect2(housing.position+Vector2(1,2)*scale_,housing.size),Color("#142225"))
	painter.draw_rect(housing,face)
	painter.draw_rect(housing.grow(-2.0*scale_),ink)
	if symbol=="warning":
		painter.draw_colored_polygon(PackedVector2Array([at+Vector2(0,-6)*scale_,at+Vector2(-6,5)*scale_,at+Vector2(6,5)*scale_]),face)
		painter.draw_line(at-Vector2(0,2)*scale_,at+Vector2(0,1)*scale_,ink,1.15*scale_)
		painter.draw_circle(at+Vector2(0,3.35)*scale_,.95*scale_,ink)
	elif symbol=="breaker":
		painter.draw_rect(Rect2(at-Vector2(4,6)*scale_,Vector2(8,12)*scale_),Color("#776c59"))
		painter.draw_rect(Rect2(at+Vector2(-4,1)*scale_,Vector2(8,4)*scale_),face)
	else:
		painter.draw_circle(at,3.0*scale_,face)
		painter.draw_arc(at,5.0*scale_,0,TAU,12,face.darkened(.3),.9*scale_)

func exit_signal(cell: Vector2i) -> int:
	if run.cell(cell) not in ["D","E"]:
		return 0
	return 2 if run.action_at(cell)=="exit" else 1

func _draw_slide_panel(at: Vector2,tint: Color,opened: bool) -> void:
	var steel := Color("#6a6e68")*tint
	var brass := Color("#c59b6d")*tint
	for x: float in [1.0,26.0]:
		surface.draw_rect(Rect2(at+Vector2(x,1),Vector2(3,28)),steel.darkened(.22))
	if opened:
		for y: float in [2.0,26.0]:
			surface.draw_line(at+Vector2(4,y),at+Vector2(26,y),steel,1.35)
		return
	surface.draw_rect(Rect2(at+Vector2(4,4),Vector2(22,22)),steel)
	for y: float in [7.0,10.0,20.0,23.0]:
		surface.draw_line(at+Vector2(6,y),at+Vector2(24,y),steel.darkened(.40),1.25)
	surface.draw_rect(Rect2(at+Vector2(10,12),Vector2(10,5)),brass)
	surface.draw_line(at+Vector2(12,14),at+Vector2(18,14),steel.darkened(.58),1.2)

func _rug(cell: Vector2i,pos: Vector2,shade: Color) -> void:
	# Braid only the outside of a runner so adjacent pieces read as one rug.
	var braid := Color("#a87d59")*shade
	for side: Vector2i in Run.DIRECTIONS:
		if run.cell(cell+side)=="C":
			continue
		var forward := Vector2(side)
		var across := forward.orthogonal()
		var hem := pos+Vector2(15,15)+forward*12.0
		surface.draw_line(hem-across*12.0,hem+across*12.0,braid,1.45)
	var c := pos+Vector2(15,15)
	surface.draw_polyline(PackedVector2Array([c+Vector2(0,-5),c+Vector2(4,0),c+Vector2(0,5),c+Vector2(-4,0),c+Vector2(0,-5)]),braid.darkened(.3),1.0)

func exit_kind(cell: Vector2i) -> String:
	match run.cell(cell):
		"D": return "stairs"
		"E": return "street"
		_: return ""

func _stairs_glyph(painter: CanvasItem, box: Rect2, tint: Color) -> void:
	var stone := Color("#a3ae9a")*tint
	var rail := Color("#667e78")*tint
	painter.draw_rect(box.grow(-1),Color("#203234"))
	for index in 4:
		var y := 0.39+0.14*index
		var inset := 0.32-0.049*index
		var left := box.position+box.size*Vector2(inset,y)
		var right := box.position+box.size*Vector2(1.0-inset,y)
		painter.draw_line(left,right,stone,2)
		painter.draw_line(left+Vector2(0,2),right+Vector2(0,2),rail,1)
	for side: float in [1.0,-1.0]:
		var top := box.position+box.size*Vector2(.5+side*.20,.33)
		var bottom := box.position+box.size*Vector2(.5+side*.38,.87)
		painter.draw_line(top,bottom,rail,1.7)

func _draw_exit(cell: Vector2i,pos: Vector2,tint: Color) -> void:
	var ready := exit_signal(cell)==2
	var light := Color("#b9ecba") if ready else Color("#dc8457")
	var door_tint := tint.lightened(.23)
	if exit_kind(cell)=="stairs":
		_stairs_glyph(surface,Rect2(pos,Vector2(TILE,TILE)),door_tint.lightened(.36))
	else:
		_tile(15 if ready else 16,pos,Vector2(TILE,TILE),door_tint,surface)
	# Mounted at the doorway, also uses a shape so color is not the only signal.
	var panel := Rect2(pos+Vector2(7,2),Vector2(16,7))
	if run.dist(cell,run.player)<=5:
		var spill := light
		spill.a = .15
		surface.draw_circle(panel.get_center(),14.0,spill)
	surface.draw_rect(panel,Color("#26362f"))
	var c := panel.get_center()
	if ready:
		surface.draw_polyline(PackedVector2Array([c+Vector2(-4,1),c+Vector2(0,-2),c+Vector2(4,1)]),light,1.5)
	else:
		surface.draw_line(c-Vector2(4,0),c+Vector2(4,0),light,1.5)

func _wing_edge(at: Vector2i) -> bool:
	for direction: Vector2i in Run.DIRECTIONS:
		if run.cell(at+direction)!="#":
			return true
	return false

func _ledger_glyph(painter: CanvasItem, at: Vector2, scale_: float) -> void:
	painter.draw_rect(Rect2(at,Vector2(17,19)*scale_),Color("#a97c4e"))
	painter.draw_rect(Rect2(at+Vector2(2,2)*scale_,Vector2(13,15)*scale_),HONEY)
	for y in [5,8,11]:
		painter.draw_rect(Rect2(at+Vector2(4,y)*scale_,Vector2(9,1)*scale_),Color("#6a614d"))

func watcher_hint_tiles() -> Array[Vector2i]:
	if not run.end_state.is_empty() or run.dist(run.player,run.enemy)>6:
		return []
	return run.watched_tiles()

func _watcher_light() -> void:
	for cell: Vector2i in watcher_hint_tiles():
		var origin := MAP_CORNER+Vector2(cell)*TILE
		var warmth := Color("#d9a371")
		warmth.a = .35 if run.dist(run.enemy,cell)<=3 else .22
		draw_rect(Rect2(origin+Vector2(2,2),Vector2(TILE-4,TILE-4)),Color(0.85,0.59,0.36,.065))
		for corner: Vector2 in [Vector2(3,3),Vector2(TILE-3,TILE-3)]:
			var side := 1.0 if corner.x<10 else -1.0
			var at := origin+corner
			draw_line(at,at+Vector2(5*side,0),warmth,1.15)
			draw_line(at,at+Vector2(0,5*side),warmth,1.15)

func _draw_pursuit_signal() -> void:
	if run.noise_time<=0.0 or run.heard_target==Run.NONE:
		return
	var at := _at(Vector2(run.heard_target))
	if run.target_signal==Run.TargetSignal.SIGHT:
		# Direct sight already has a line; only mark the spot when that line breaks.
		if run.visible_watch:
			return
		var mark := Color("#e88b79")
		mark.a = .84*smoothstep(0.0,.48,run.noise_time)
		for side: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(-1,1),Vector2(1,1)]:
			var corner := at+side*12.0
			draw_line(corner,corner-Vector2(side.x*5,0),mark,1.65,true)
			draw_line(corner,corner-Vector2(0,side.y*5),mark,1.65,true)
		return
	var ring := 5.0+fposmod(motion_clock*24.0,13.0)
	draw_arc(at,ring,0,TAU,22,Color("#edd080a1") if run.forced_sound else Color("#eb9d6c6b"),1.4)

func _map_motion() -> void:
	_watcher_light()
	if run.ledger_time>0.0:
		var paper := _at(Vector2(run.marker("R")))+Vector2(-10,14)
		draw_rect(Rect2(paper,Vector2(20,3)),Color("#213030"))
		draw_rect(Rect2(paper,Vector2(20*(1.0-run.ledger_time/Run.LEDGER_WAIT),3)),HONEY)
	if run.bell_left>0.0:
		var spring := _at(Vector2(run.armed_bell))
		var sweep := TAU*run.bell_left/Run.BELL_DELAY
		draw_arc(spring,12.5,0.0,TAU,24,BLACK,4.0,true)
		draw_arc(spring,12.5,-PI*.5,-PI*.5+sweep,24,HONEY,2.4,true)
	_draw_pursuit_signal()
	var near := _action_focus()
	if near!=Run.NONE:
		draw_rect(Rect2(_at(Vector2(near))-Vector2(11,11),Vector2(22,22)),Color("#f7cd8caf"),false,1)
	# Secondary targets take a direct tile tap, not the current Actuar command.
	for alternate: Vector2i in alternate_touch_actions(near):
		var center := _at(Vector2(alternate))
		var ink := Color("#e0c995")
		for side: Vector2 in [Vector2(-1,-1),Vector2(1,1)]:
			var corner := center+side*11.0
			draw_line(corner,corner-Vector2(side.x*5,0),ink,1.35)
			draw_line(corner,corner-Vector2(0,side.y*5),ink,1.35)

	var my_center := _at(view_player)
	var ghost := _at(view_enemy)
	if run.player_sees_watcher():
		if run.visible_watch:
			draw_line(ghost,my_center,Color("#de735c73"),2.0)
		var pacing := view_enemy.distance_squared_to(Vector2(run.enemy))>.008
		var pace_phase := int(motion_clock*8.0)%2
		var sight := (Run.DIRECTIONS.find(run.enemy_facing)+4)%4
		var enemy_frame := 40+sight*2+(pace_phase if pacing else 0)
		var rise := 1.0 if pacing and pace_phase==1 else 0.0
		draw_ellipse(ghost+Vector2(0,8),13.0-rise,5.0,Color("#151522"))
		if run.visible_watch:
			draw_arc(ghost+Vector2(0,8),14.0,0,TAU,24,Color("#e38e6955"),1.0)
		_tile(enemy_frame,ghost-Vector2(15,21+rise),Vector2(30,31),Color("#ffd7bc") if run.visible_watch else Color("#ede1c5"))
	if echo_for>0.0 and echo_cell!=Run.NONE:
		var color := Color("#e8bf7c")
		color.a = .65*minf(1.0,echo_for/.23)
		var arc_origin := _at(Vector2(echo_cell))
		var direction := Vector2(echo_cell-run.player).angle()
		var swept := direction+PI
		var r := 7.0+(1.0-echo_for/.40)*5.0
		draw_arc(arc_origin,r,swept-.57,swept+.57,10,color,1.35,true)
		draw_arc(arc_origin,r+4.0,swept-.44,swept+.44,10,color,1.1,true)
	var moving := view_player.distance_squared_to(Vector2(run.player))>.007
	var phase := int(motion_clock*13.0)%2
	var facing := (Run.DIRECTIONS.find(run.facing)+4)%4
	var player_frame := 32+facing*2+phase if moving else 17+facing
	var lift := 1.0 if moving and phase==1 else 0.0
	draw_ellipse(my_center+Vector2(0,7),12.0-lift,5.0,Color("#1a2929"))
	_tile(player_frame,my_center-Vector2(13,18+lift),Vector2(26,28),Color("#c1d9b3") if run.hiding() else Color.WHITE)
	if run.hiding():
		draw_arc(my_center,13,0,TAU,20,Color("#a1c9a884"),1.0)

func _draw_dpad() -> void:
	for direction: Vector2i in Run.DIRECTIONS:
		var center := _pad_point(direction)
		var box := Rect2(center-DPAD_SIZE*.5,DPAD_SIZE)
		var pressed := direction==pressed_direction and step_flash>0.0
		draw_rect(Rect2(box.position+Vector2(0,3),box.size),Color("#0c171c"))
		draw_rect(box,Color("#b28d62") if pressed else Color("#26383f"))
		draw_rect(box, HONEY if pressed else Color("#546e6c"),false,1.3)
		var forward := Vector2(direction)
		var side := forward.orthogonal()
		var tint := BLACK if pressed else FACE
		draw_polyline(PackedVector2Array([center-forward*3.0+side*7.0,center+forward*4.0,center-forward*3.0-side*7.0]),tint,2.7,true)

func _draw_underlay() -> void:
	var offset := _scene_offset()
	var scale_ := Vector2(underlay.size)/get_viewport_rect().size
	surface.draw_set_transform_matrix(Transform2D(0.0,scale_,0.0,offset*scale_))
	# Carry the floor into the touch area; the handset no longer sees a dark mat around a game.
	var bounds := Rect2(-offset,get_viewport_rect().size)
	surface.draw_rect(bounds,BLACK)
	var first_column := floori(bounds.position.x/TILE)
	var last_column := ceili(bounds.end.x/TILE)
	var first_row := floori((bounds.position.y-MAP_CORNER.y)/TILE)
	var last_row := ceili((bounds.end.y-MAP_CORNER.y)/TILE)
	for row in range(first_row,last_row):
		for column in range(first_column,last_column):
			if column>=0 and column<13 and row>=0 and row<18:
				continue
			if run.level==2:
				continue
			var tile := 28+posmod(column+row,2) if run.level==1 else posmod(column*7+row*41,4)
			var coord := MAP_CORNER+Vector2(column,row)*TILE
			_tile(tile,coord,Vector2(TILE,TILE),Color("#41545a"),surface)
	_room()

func _sound_icon() -> void:
	var center := Vector2(353,64)
	draw_circle(center,21.0,Color("#25363d"))
	var base := PackedVector2Array([Vector2(-10,-3),Vector2(-5,-3),Vector2(0,-8),
		Vector2(0,8),Vector2(-5,3),Vector2(-10,3)])
	for i in range(base.size()):
		base[i] += center
	draw_colored_polygon(base,FACE)
	if quiet:
		draw_line(center+Vector2(5,-4),center+Vector2(12,4),WARM,1.8,true)
		draw_line(center+Vector2(5,4),center+Vector2(12,-4),WARM,1.8,true)
	else:
		draw_arc(center+Vector2(1,0),6.0,-.8,.8,10,FACE,1.45,true)
		draw_arc(center+Vector2(1,0),10.0,-.86,.86,12,FACE,1.45,true)

func _draw() -> void:
	var offset := _scene_offset()
	draw_set_transform(offset)
	var bounds := Rect2(-offset,get_viewport_rect().size)
	if is_instance_valid(underlay) and underlay.is_inside_tree():
		draw_texture_rect(underlay.get_texture(),bounds,false)
	_copy("HOTEL 13",Vector2(24,59),29,FACE)
	_copy("0%d  /  %s" % [run.level+1,Run.FLOOR_NAMES[run.level]],Vector2(26,82),14,HONEY)
	_sound_icon()
	_map_motion()
	var goal_text := "Encuentra la llave" if run.level==0 and not run.has_key else ("Sube al vestíbulo" if run.level==0 else ("Devuelve la corriente" if not run.power else "Sal a la calle"))
	if run.level==2:
		goal_text = "Vuelve a la calle" if run.returning_to_street else "Habitación 13"
	var status := "Te ha visto" if run.visible_watch else ("Fuera de la vista" if run.hiding() else "")
	if status.is_empty():
		_center(notice if notice_for>0 else goal_text,Vector2(195,662),15,HONEY)
	else:
		_center(status,Vector2(195,657),15,WARM if run.visible_watch else FACE)
		_center(goal_text,Vector2(195,679),12,HONEY)
	_draw_dpad()
	var action_tile := _action_focus()
	var action := run.action_at(action_tile)
	var action_tint := Color("#b06b4d") if action=="emergency_power" else Color("#b28d62")
	draw_circle(ENTER,54,action_tint if not action.is_empty() else Color("#323e43"))
	draw_arc(ENTER,54,0,TAU,44,HONEY if not action.is_empty() else Color("#687977"),1.3)
	var picture: int = {"locked":16,"key":13,"door":9,"shut":10,"exit":15,"room13":9,"leave_wing":15,"listen":12}.get(action,15)
	if exit_kind(action_tile)=="stairs":
		_stairs_glyph(self,Rect2(ENTER-Vector2(18,18),Vector2(36,36)),Color.WHITE)
	elif action in ["ledger","ledger_opening"]:
		_ledger_glyph(self,ENTER-Vector2(14,15),1.6)
	elif action=="listen":
		_draw_listen_icon(ENTER)
		# Button feedback only. A map echo still needs a real audible footstep.
		if listen_response>0.0:
			var response := Color("#e6f4ce")
			response.a = listen_response/.46
			var radius := 25.0+(1.0-response.a)*13.0
			draw_arc(ENTER,radius,-.72,.72,15,response,2.1,true)
			draw_arc(ENTER,radius,PI-.72,PI+.72,15,response,2.1,true)
	elif action=="bell":
		_bell_glyph(self,ENTER,BellFace.READY,1.9)
	elif action in ["power","emergency_power"]:
		_power_symbol(self,ENTER,panel_marker(run.nearby()),1.75)
	else:
		_tile(picture,ENTER-Vector2(18,18),Vector2(36,36),Color.WHITE if not action.is_empty() else Color("#92978a"))
	_center(_action_copy(action),Vector2(ENTER.x,ACTION_LABEL_BASELINE),ACTION_LABEL_FONT,FACE)
	if action in ["door","ledger"] or (action=="bell" and run.can_wind_bell(run.nearby())):
		var gesture_hint := "Suelta para cancelar" if run.quiet_search_held() else ("Mantén: sin ruido" if action!="bell" else "Mantén: dar cuerda")
		_center(gesture_hint,Vector2(ENTER.x,ACTION_HINT_BASELINE),ACTION_HINT_FONT,HONEY)
		if run.easing_left>0.0:
			draw_arc(ENTER,54,-PI*.5,-PI*.5+TAU*(1.0-run.easing_left/run.ease_total()),32,HONEY,3.8)
	if not run.end_state.is_empty():
		draw_rect(bounds,Color("#0c151acb"))
		var report := report_evidence_card()
		var return_available := run.end_state=="room13"
		var panel_height := 294 if return_available else (260 if report.has_area() else 230)
		draw_rect(Rect2(37,315,316,panel_height),Color("#27373d"))
		var ending: String = run.end_state
		var title: String = {"escaped":"Ya estás fuera","caught":"Te encontró","left":"Te das la vuelta","room13":"Habitación 13"}[ending]
		var retained := withdrawal_evidence_card()
		if ending=="room13":
			_draw_room_reveal()
		elif report.has_area() or retained.has_area():
			_center("Sales con el registro" if retained.has_area() else title,Vector2(195,350),25,FACE)
			_draw_ledger_report(retained if retained.has_area() else report)
			var receipt_line := withdrawal_receipt_line()
			if not receipt_line.is_empty():
				_center(receipt_line,Vector2(195,437),14,HONEY)
		else:
			_center(title,Vector2(195,388),30,FACE if ending!="caught" else WARM)
			var caption: String = {"escaped":_escape_caption(),"caught":_capture_caption(),"left":"Dejas la luz encendida."}[ending]
			_center(caption,Vector2(195,421),13,FACE)
		var follow_area := report_follow_target()
		var replay_area := replay_target()
		if follow_area.has_area():
			draw_rect(follow_area,Color("#b29369"))
			draw_rect(follow_area,HONEY,false,1)
			_center("Seguir el registro",follow_area.get_center()+Vector2(0,5),16,BLACK)
		draw_rect(replay_area,Color("#47594f") if follow_area.has_area() else Color("#b29369"))
		if follow_area.has_area():
			draw_rect(replay_area,Color("#798781"),false,1)
		_center(replay_copy(),replay_area.get_center()+Vector2(0,6),17,FACE if follow_area.has_area() else BLACK)
		if follow_area.has_area() and report_focus>=0:
			var focused := replay_area if report_focus==1 else follow_area
			draw_rect(focused.grow(3),FACE,false,1.4)
		if return_available:
			draw_rect(ROOM_RETURN,Color("#47594f"))
			draw_rect(ROOM_RETURN,HONEY,false,1)
			_center("Volver al ala · Esc",ROOM_RETURN.get_center()+Vector2(0,6),16,HONEY)
		if room_audit_open:
			_draw_room_audit()

func replay_copy() -> String:
	return "Reintentar" if run.end_state=="caught" else "Jugar de nuevo"

func report_follow_target() -> Rect2:
	return REPORT_FOLLOW if report_evidence_card().has_area() else Rect2()

func replay_target() -> Rect2:
	return REPORT_REPLAY if report_evidence_card().has_area() else REPLAY

func report_evidence_card() -> Rect2:
	return LEDGER_CARD if run.end_state=="escaped" and run.has_ledger else Rect2()

func withdrawal_evidence_card() -> Rect2:
	return LEDGER_CARD if run.end_state=="left" and run.has_ledger else Rect2()

func withdrawal_receipt_line() -> String:
	if not withdrawal_evidence_card().has_area() or room_receipt==Receipt.NONE:
		return ""
	if platform_tag:
		return wagon_evidence_line()
	if room_dispatch:
		return "Parte 13 · 03:17"
	return "Calco legible" if room_receipt==Receipt.READABLE else "Calco borroso"

func wagon_evidence_line() -> String:
	return ["Etiqueta del vagón 06","Vagón 06 · Muelle Norte","Vagón 06 · Muelle Norte · A. Lago"][platform_evidence]

func report_entry_fields(area: Rect2) -> Array:
	if not area.has_area():
		return []
	var p := area.position
	return [
		["Ayer",Rect2(p+Vector2(9,8),Vector2(54,29)),16],
		["Tu nombre",Rect2(p+Vector2(66,8),Vector2(122,29)),18],
		["13",Rect2(p+Vector2(196,8),Vector2(49,29)),20],
	]

func _draw_ledger_report(area: Rect2) -> void:
	var p := area.position
	draw_rect(area.grow(2),Color("#1c282d"))
	draw_rect(area,Color("#713f38"))
	draw_rect(area.grow(-4),Color("#d8c29a"))
	var ink := Color("#433130")
	for y in [6.0,39.0]:
		draw_line(p+Vector2(8,y),p+Vector2(246,y),Color("#b29972"),1.0)
	var fields := report_entry_fields(area)
	for index in range(fields.size()):
		var field: Array = fields[index]
		var cell: Rect2 = field[1]
		if index==2:
			draw_rect(cell,Color("#b2795a"))
			draw_rect(cell.grow(-2),ink,false,1)
		elif index==0:
			draw_line(Vector2(cell.end.x,cell.position.y+2),cell.end-Vector2(0,2),Color("#b29972"),1.0)
		_center(field[0],cell.get_center()+Vector2(0,6),field[2],ink)

func mirror_tile() -> int:
	# Two short turns, drawn independently of the character outside the room.
	if reveal_age<.32:
		return 17
	return 18 if reveal_age<.54 else 19

func _draw_listen_icon(center: Vector2) -> void:
	var ink := Color("#172729")
	var profile := PackedVector2Array([Vector2(-13,-3),Vector2(-13,-10),Vector2(-7,-16),
		Vector2(5,-16),Vector2(12,-10),Vector2(12,-2),Vector2(6,5),Vector2(4,11),
		Vector2(-1,15),Vector2(-7,12),Vector2(-7,7)])
	for i in range(profile.size()):
		profile[i] += center
	draw_polyline(profile,ink,3.0,true)
	draw_arc(center+Vector2(-.5,-5),6.8,-PI,.8,11,ink,2.4,true)
	draw_line(center+Vector2(0,0),center+Vector2(-3,6),ink,2.4,true)

func _toggle_room_light() -> void:
	room_light_on = not room_light_on
	room_glare_left = 0.0
	if room_light_on:
		room_imprint_examined = false

func _follow_dispatch() -> void:
	if room_audit_open and room_dispatch and run.end_state=="room13":
		_open_hatch(true)

func _open_hatch(platform_mode := false) -> void:
	_unwind_input()
	hatch_overlay = HatchView.new()
	if platform_mode:
		hatch_overlay.platform = HatchView.Platform.new()
		hatch_overlay.quiet = quiet
		hatch_overlay.toggle_sound.connect(_toggle_sound)
	hatch_overlay.position = _scene_offset()
	hatch_overlay.retreat.connect(_leave_hatch)
	hatch_overlay.receipt_ready.connect(_carry_receipt)
	add_child(hatch_overlay)

func _carry_receipt(readable: bool) -> void:
	if readable:
		room_receipt = Receipt.READABLE
	elif room_receipt == Receipt.NONE:
		room_receipt = Receipt.SMUDGED
	if cloud_save:
		_save_checkpoint()

func room_receipt_card() -> Rect2:
	return Rect2(103,386,28,30) if run.end_state=="room13" and room_receipt!=Receipt.NONE else Rect2()

func _toggle_room_audit() -> void:
	room_audit_open = not room_audit_open
	room_audit_note = ""
	queue_redraw()

func _match_room_slot(yesterday: bool) -> void:
	if room_dispatch:
		return
	if room_receipt!=Receipt.READABLE:
		room_audit_note = "La fecha no se lee. El cajón no cede."
	elif not yesterday:
		room_audit_note = "El sello no encaja. Recuperas el calco."
	else:
		room_dispatch = true
		if cloud_save:
			_save_checkpoint()
		if audio_ready and not quiet and DisplayServer.get_name()!="headless":
			if not latch_sample:
				latch_sample = _latch_sound()
			chime.stream = latch_sample
			chime.pitch_scale = .84
			chime.volume_db = -12.0
			chime.play()
	queue_redraw()

func _draw_room_audit() -> void:
	var panel := Rect2(37,302,316,316 if room_dispatch else 243)
	draw_rect(panel,Color("#26363b"))
	draw_rect(panel,Color("#63584a"),false,1)
	_center("Cajón de partes",Vector2(195,330),20,FACE)
	if room_dispatch:
		draw_rect(Rect2(67,347,256,109),Color("#151e21"))
		draw_rect(Rect2(81,355,227,81),Color("#d4bd90"))
		_center("PARTE 13  ·  03:17",Vector2(195,380),17,BLACK)
		draw_line(Vector2(96,391),Vector2(294,391),Color("#8d7455"),1)
		_center("Paso de ropa · ala cerrada" if platform_evidence==2 else "Traslado por el andén de servicio",Vector2(195,414),13,BLACK)
		_center(wagon_evidence_line() if platform_tag else "Guardas el parte y tu calco.",Vector2(195,451),13,FACE)
		draw_rect(AUDIT_PLATFORM,Color("#47594f"))
		draw_rect(AUDIT_PLATFORM,HONEY,false,1)
		_center("Ir al andén · E",AUDIT_PLATFORM.get_center()+Vector2(0,6),16,HONEY)
	else:
		draw_rect(Rect2(81,343,227,39),Color("#ccb98e") if room_receipt==Receipt.READABLE else Color("#817870"))
		_center("AYER   ·   TU NOMBRE   ·   13" if room_receipt==Receipt.READABLE else "13   ·   Fecha corrida",Vector2(195,368),15,BLACK)
		for index in 2:
			var slot: Rect2 = AUDIT_YESTERDAY if index==0 else AUDIT_TODAY
			draw_rect(slot,Color("#495248"))
			draw_rect(Rect2(slot.position+Vector2(9,8),Vector2(slot.size.x-18,6)),BLACK)
			_center("Ayer · 1" if index==0 else "Hoy · 2",slot.get_center()+Vector2(0,11),15,HONEY)
		_center(room_audit_note if not room_audit_note.is_empty() else "Busca la ranura del mismo día.",Vector2(195,463),13,FACE)
	draw_rect(AUDIT_BACK,Color("#3a484a"))
	draw_rect(AUDIT_BACK,Color("#798781"),false,1)
	_center("Volver al cuarto",AUDIT_BACK.get_center()+Vector2(0,6),15,FACE)

func _leave_hatch() -> void:
	hatch_overlay.controls_enabled = false
	if hatch_overlay.platform!=null and hatch_overlay.platform.finished:
		platform_tag = true
		platform_evidence = maxi(platform_evidence,hatch_overlay.platform.evidence)
		if cloud_save:
			_save_checkpoint()
	hatch_overlay.queue_free()
	hatch_overlay = null
	queue_redraw()

func _examine_room_glass() -> void:
	if room_light_on:
		room_glare_left = GLASS_GLARE
	else:
		room_imprint_examined = true
	queue_redraw()

func room_glare_visible() -> bool:
	return run.end_state=="room13" and room_light_on and room_glare_left>0.0

func room_imprint_visible() -> bool:
	return run.end_state=="room13" and room_imprint_examined and room_lighting<.12

func _draw_room_reveal() -> void:
	var reveal := smoothstep(.08,.57,reveal_age)
	var glow := reveal*room_lighting
	draw_rect(Rect2(67,321,256,108),Color("#101820").lerp(Color("#172027"),glow))
	# Ambient bedside light makes the room warmer, but the glass keeps its own light.
	for i in range(5):
		draw_line(Vector2(68,395+i*6),Vector2(321,395+i*6),Color("#1a242e").lerp(Color("#2c3339"),glow),1.0)
	draw_rect(Rect2(85,350,51,43),Color("#171f28").lerp(Color("#263035"),glow))
	draw_rect(Rect2(90,354,41,17),Color("#212d37").lerp(Color("#3a494c"),glow))
	draw_rect(Rect2(92,388,42,4),Color("#352f31").lerp(Color("#6b5140"),glow))
	if glow>.0:
		draw_colored_polygon(PackedVector2Array([Vector2(280,356),Vector2(229,405),Vector2(322,405)]),Color(1.0,.73,.38,.07*glow))
	draw_rect(Rect2(152,325,86,96),Color("#53413a").lerp(Color("#85644c"),glow))
	draw_rect(Rect2(158,331,74,84),Color("#212e3a").lerp(Color("#3a5362"),reveal*(.58+.42*room_lighting)))
	var glass_color := Color("#40535b").lerp(Color("#9bbbc5").lerp(Color("#dfdbbd"),room_lighting),reveal)
	_tile(mirror_tile(),Vector2(174,341),Vector2(42,57),glass_color)
	draw_line(Vector2(160,359),Vector2(183,333),Color("#77909f"),1.0)
	draw_line(Vector2(160,368),Vector2(190,334),Color("#4b6578"),1.0)
	if room_glare_visible():
		var flash := smoothstep(0.0,GLASS_GLARE,room_glare_left)*room_lighting
		# Looking into the lit glass catches the bedside light, not another clue.
		draw_colored_polygon(PackedVector2Array([Vector2(230,337),Vector2(230,352),
			Vector2(193,398),Vector2(184,398)]),Color(1.0,.83,.57,.45*flash))
		draw_line(Vector2(184,397),Vector2(228,340),Color(1.0,.93,.72,.72*flash),1.6,true)
	# In the dark, a tiny spot of silver marks where the print can be read.
	if room_lighting<.12:
		if room_imprint_visible():
			var seal := Color("#b5d4ce")
			draw_rect(Rect2(210,391,18,14),seal,false,1)
			_center("13",Vector2(219,402),10,seal)
		else:
			draw_line(Vector2(221,398),Vector2(225,394),Color("#b5d4ce"),1.5)
	draw_rect(Rect2(260,373,42,18),Color("#202b36").lerp(Color("#39424a"),glow))
	var base := Color("#576062").lerp(Color("#9b815b"),glow)
	draw_rect(Rect2(273,369,14,4),base)
	draw_line(Vector2(280,353),Vector2(280,369),base,2.0)
	var shade := PackedVector2Array([Vector2(273,346),Vector2(287,346),Vector2(292,359),Vector2(268,359)])
	draw_colored_polygon(shade,Color("#4e5e67").lerp(HONEY,glow))
	draw_line(Vector2(290,359),Vector2(290,365),Color("#96a3a2").lerp(HONEY,glow),1.0)
	draw_circle(Vector2(290,365),1.4,Color("#96a3a2").lerp(HONEY,glow))
	var receipt := room_receipt_card()
	if receipt.has_area():
		var ink := Color("#433130")
		_center("Papel · F",Vector2(115,380),12,HONEY)
		if room_dispatch:
			draw_rect(Rect2(72,390,39,22),Color("#998465"))
			_center("03:17",Vector2(91,405),10,BLACK)
		draw_rect(receipt.grow(2),Color("#142228"))
		draw_rect(receipt,Color("#d7c399") if room_receipt==Receipt.READABLE else Color("#817870"))
		if room_receipt==Receipt.READABLE:
			_center("13",receipt.get_center()+Vector2(0,5),16,ink)
		else:
			draw_line(receipt.position+Vector2(6,12),receipt.position+Vector2(22,21),ink,4)

	if room_imprint_visible():
		draw_rect(FOLLOW,Color("#47594f"))
		draw_rect(FOLLOW,HONEY,false,1)
		_center("Postigo de servicio · E",Vector2(195,440),15,HONEY)
	else:
		_center("Habitación 13",Vector2(195,445),17,HONEY)

func _capture_caption() -> String:
	match run.capture_cause:
		"sound": return "El ruido lo guio hasta ti."
		"sight": return "Te vio desde el pasillo."
		"lure": return "Se acercó a la distracción."
		_: return "Os cruzasteis en su ronda."

func _escape_caption() -> String:
	return "Habitación 13. Tu nombre, de ayer." if run.has_ledger else "La calle está en silencio."

func _action_copy(action: String) -> String:
	if action=="door" and run.level==2 and run.nearby()==Run.LINEN_CROSSOVER:
		return "Paso de ropa"
	if run.level==0:
		if action=="exit": return "Subir"
		if action=="locked": return "Falta la llave"
	return {"ledger":"Abrir registro","ledger_opening":"Abriendo…","locked":"Cerrado","key":"Recoger","door":"Abrir","shut":"Cerrar","bell":"Tocar","power":"Subir corriente","emergency_power":"Relé rápido · ruido","exit":"Salir","room13":"Abrir habitación","leave_wing":"Volver a la calle","listen":"Escuchar"}.get(action,"Actuar")
