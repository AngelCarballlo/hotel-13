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
const ARROW_KEYS := {KEY_UP: Vector2i.UP, KEY_RIGHT: Vector2i.RIGHT, KEY_DOWN: Vector2i.DOWN, KEY_LEFT: Vector2i.LEFT}
const ENTER := Vector2(304,732)
const FACE := Color("#d0d5b9")
const HONEY := Color("#f5cf82")
const WARM := Color("#e6a180")
const BLACK := Color("#111c23")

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
var last_touch_msec := -999
var pressed_direction := Vector2i.ZERO
var step_flash := 0.0
var notice := ""
var notice_for := 0.0
var seen_event := -1
var use_hint := true
var quiet := false
var audio_ready := false
var world_dim := false
var chime := AudioStreamPlayer.new()
var bell_sample: AudioStreamWAV
var portraits: Font = ThemeDB.fallback_font

# Render the room to a native-size texture only when a visible tile changes.
var underlay := SubViewport.new()
var surface := Node2D.new()
var last_surface: Array = []

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(score)
	add_child(chime)
	underlay.name = "FloorCache"
	underlay.disable_3d = true
	underlay.gui_disable_input = true
	underlay.world_2d = World2D.new()
	underlay.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(underlay)
	surface.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	underlay.add_child(surface)
	surface.draw.connect(_draw_underlay)
	get_viewport().size_changed.connect(_refresh_underlay)
	_follow_floor()
	_refresh_underlay()
	queue_redraw()

func _follow_floor() -> void:
	view_player = Vector2(run.player)
	view_enemy = Vector2(run.enemy)
	previous_level = run.level
	if audio_ready:
		score.switch_to("desk" if run.level==0 else "midnight")
	step_flash = 0.0

func _process(dt: float) -> void:
	if world_dim:
		return
	var before_player := view_player
	var before_enemy := view_enemy
	var before_notice := notice_for > 0.0
	var before_step := step_flash > 0.0
	var before_noise := run.noise_time > 0.0
	var before_watch := run.visible_watch
	var before_end := run.end_state
	motion_clock += dt
	notice_for = maxf(0,notice_for-dt)
	step_flash = maxf(0.0,step_flash-dt)
	run.tick(minf(dt,.10))
	if run.level != previous_level:
		_follow_floor()
	else:
		var settle := 1.0-exp(-dt*21.0)
		var player_target := Vector2(run.player)
		var enemy_target := Vector2(run.enemy)
		view_player = player_target if view_player.distance_squared_to(player_target)<.000001 else view_player.lerp(player_target,settle)
		view_enemy = enemy_target if view_enemy.distance_squared_to(enemy_target)<.000001 else view_enemy.lerp(enemy_target,1.0-exp(-dt*13.0))
	var changed := seen_event!=run.serial
	if changed:
		seen_event = run.serial
		_event(run.event)
	_refresh_underlay()
	if changed or before_player!=view_player or before_enemy!=view_enemy or before_step!=(step_flash>0.0) or before_notice!=(notice_for>0.0) or before_noise or run.noise_time>0.0 or before_watch!=run.visible_watch or before_end!=run.end_state:
		queue_redraw()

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
	var stamp := [logical,physical,run.level,run.player,run.has_key,run.power,run.doors.hash(),run.spent_bells.hash(),enemy_decoration]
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

func _step(direction: Vector2i) -> void:
	_enable_audio()
	pressed_direction = direction
	step_flash = .11
	run.walk(direction)
	queue_redraw()

func _unwind_input() -> void:
	fingers.clear()
	step_flash = 0.0

func _input(e: InputEvent) -> void:
	# Godot can emit its compatibility mouse press before its physical touch on Web.
	if world_dim or e.device==InputEvent.DEVICE_ID_EMULATION:
		return
	if e is InputEventKey and not e.echo and e.pressed:
		if e.physical_keycode in ARROW_KEYS:
			if run.end_state.is_empty():
				_step(ARROW_KEYS[e.physical_keycode])
			get_viewport().set_input_as_handled()
		elif e.physical_keycode in [KEY_SPACE,KEY_ENTER]:
			_enable_audio()
			_use()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode == KEY_M:
			_toggle_sound()
			get_viewport().set_input_as_handled()
	elif e is InputEventScreenTouch:
		last_touch_msec = Time.get_ticks_msec()
		if e.pressed and not e.is_canceled():
			if not fingers.has(e.index):
				fingers[e.index] = true
				_press(e.position)
		else:
			fingers.erase(e.index)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		last_touch_msec = Time.get_ticks_msec()
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.pressed and Time.get_ticks_msec()-last_touch_msec>200:
		_press(e.position)
		get_viewport().set_input_as_handled()

func _scene_offset() -> Vector2:
	return (get_viewport_rect().size-DESIGN_SIZE)*.5

func _press(at: Vector2) -> void:
	at -= _scene_offset()
	_enable_audio()
	if Rect2(329,39,48,48).has_point(at):
		_toggle_sound()
		return
	if not run.end_state.is_empty():
		if Rect2(85,457,220,58).has_point(at):
			_retry()
		return
	for direction: Vector2i in Run.DIRECTIONS:
		var center := _pad_point(direction)
		# Give the visible key a few extra pixels of touch area without overlapping its neighbor.
		if Rect2(center-Vector2(27,27),Vector2(54,54)).has_point(at):
			_step(direction)
			return
	if at.distance_to(ENTER)<61.0:
		_use()
	elif Rect2(MAP_CORNER,Vector2(13*TILE,18*TILE)).has_point(at):
		_touch_tile(_from_screen(at))

func _use() -> void:
	if not run.end_state.is_empty():
		_retry()
		return
	var candidate := run.nearby()
	if candidate!=Run.NONE:
		run.interact(candidate)

func _touch_tile(at: Vector2i) -> void:
	# Map taps can act or take one local step, never queue movement off-screen.
	var adjacent := run.dist(run.player,at)
	if adjacent<=1 and not run.action_at(at).is_empty():
		run.interact(at)
	elif adjacent==1:
		_step(at-run.player)

func _retry() -> void:
	run = Run.new()
	_unwind_input()
	_follow_floor()
	queue_redraw()

func _event(key: String) -> void:
	use_hint = not run.started
	match key:
		"key": _say("Llave de servicio",1.3)
		"bell":
			_say("Alguien ha oído el timbre",1.4)
			if not quiet and DisplayServer.get_name()!="headless":
				if not bell_sample:
					bell_sample = _bell_sound()
				chime.stream = bell_sample
				chime.volume_db = -9.0
				chime.play()
		"power": _say("Se levanta la persiana",1.5)
		"locked": _say("Falta la llave" if run.level==0 else "Falta corriente",1.4)
		"escaped","caught":
			score.switch_to("report" if key=="escaped" else "")
			_unwind_input()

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
	queue_redraw()
	score.set_enabled(not quiet)
	if quiet:
		chime.stop()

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

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		_unwind_input()
		world_dim = true
		if audio_ready:
			score.silence_now()
	elif what in [NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_WM_WINDOW_FOCUS_IN]:
		world_dim = false
		if audio_ready and not quiet:
			score.switch_to("")
			score.switch_to("desk" if run.level==0 else "midnight")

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
				_tile(6+(x*3+y*5)%3,pos,Vector2(TILE,TILE),shade,surface)
				var edge := Color("#739181") if light else Color("#4c6b68")
				if run.cell(at+Vector2i.DOWN)!="#":
					surface.draw_rect(Rect2(pos+Vector2(0,TILE-3),Vector2(TILE,2)),edge)
				if run.cell(at+Vector2i.RIGHT)!="#":
					surface.draw_rect(Rect2(pos+Vector2(TILE-3,0),Vector2(2,TILE)),edge.darkened(.17))
				if WALL_ART[run.level].has(at):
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
			if kind=="C":
				floor_code = 4
			_tile(floor_code,pos,Vector2(TILE,TILE),shade,surface)
			match kind:
				"+":
					_tile(10 if run.doors.has(at) else 9,pos,Vector2(TILE,TILE),shade.lightened(.13),surface)
				"H": _tile(11,pos,Vector2(TILE,TILE),shade.lightened(.12),surface)
				"L":
					for radius: float in [27.0,23.0,19.0,15.0]:
						surface.draw_circle(_at(Vector2(at)),radius,Color("#fbc97513"))
					_tile(12,pos,Vector2(TILE,TILE),Color.WHITE,surface)
				"K":
					if not run.has_key:
						_tile(13,pos,Vector2(TILE,TILE),Color.WHITE,surface)
				"B":
					_tile(12,pos,Vector2(TILE,TILE),Color("#74776d") if run.spent_bells.has(at) else WARM,surface)
				"P": _tile(14,pos,Vector2(TILE,TILE),FACE if run.power else HONEY,surface)
				"D","E":
					_tile(15 if run.action_at(at)=="exit" else 16,pos,Vector2(TILE,TILE),Color.WHITE,surface)
				".":
					if (x*17+y*11)%23==0 and at!=run.player and at!=run.enemy:
						_tile(31 if run.level==0 and at.y>7 else 25,pos,Vector2(TILE,TILE),shade,surface)

func _map_motion() -> void:
	if run.noise_time>0.0 and run.heard_target!=Run.NONE:
		var ring := 5.0+fposmod(motion_clock*24.0,13.0)
		draw_arc(_at(Vector2(run.heard_target)),ring,0,TAU,22,Color("#edd080a1") if run.forced_sound else Color("#eb9d6c6b"),1.4)
	var near := run.nearby()
	if near!=Run.NONE:
		draw_rect(Rect2(_at(Vector2(near))-Vector2(11,11),Vector2(22,22)),Color("#f7cd8caf"),false,1)
	var my_center := _at(view_player)
	var ghost := _at(view_enemy)
	if run.dist(run.player,run.enemy)<=9:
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
			var tile := 28+posmod(column+row,2) if run.level==1 else posmod(column*7+row*41,4)
			var coord := MAP_CORNER+Vector2(column,row)*TILE
			_tile(tile,coord,Vector2(TILE,TILE),Color("#41545a"),surface)
	_room()

func _draw() -> void:
	var offset := _scene_offset()
	draw_set_transform(offset)
	var bounds := Rect2(-offset,get_viewport_rect().size)
	if is_instance_valid(underlay) and underlay.is_inside_tree():
		draw_texture_rect(underlay.get_texture(),bounds,false)
	_copy("HOTEL 13",Vector2(24,59),29,FACE)
	_copy("0%d  /  %s" % [run.level+1,Run.FLOOR_NAMES[run.level]],Vector2(26,82),14,HONEY)
	draw_circle(Vector2(353,64),21,Color("#25363d"))
	_center("×" if quiet else "♪",Vector2(353,71),19,FACE)
	_map_motion()
	var goal_text := "Encuentra la llave" if run.level==0 and not run.has_key else ("Sube al vestíbulo" if run.level==0 else ("Devuelve la corriente" if not run.power else "Sal a la calle"))
	_center(notice if notice_for>0 else ("Fuera de la vista" if run.hiding() else goal_text),Vector2(195,662),15,HONEY)
	_draw_dpad()
	var action := run.action_at(run.nearby())
	draw_circle(ENTER,54,Color("#b28d62") if not action.is_empty() else Color("#323e43"))
	draw_arc(ENTER,54,0,TAU,44,HONEY if not action.is_empty() else Color("#687977"),1.3)
	var picture: int = {"locked":16,"key":13,"door":9,"shut":10,"bell":12,"power":14,"exit":15}.get(action,15)
	_tile(picture,ENTER-Vector2(18,18),Vector2(36,36),Color.WHITE if not action.is_empty() else Color("#92978a"))
	var call: String = {"locked":"Cerrado","key":"Recoger","door":"Abrir","shut":"Cerrar","bell":"Tocar","power":"Subir corriente","exit":"Salir"}.get(action,"Actuar")
	_center(call,ENTER+Vector2(0,77),13,FACE)
	if not run.end_state.is_empty():
		draw_rect(bounds,Color("#0c151acb"))
		draw_rect(Rect2(37,315,316,230),Color("#27373d"))
		var win := run.end_state=="escaped"
		_center("Ya estás fuera" if win else "Te encontró",Vector2(195,388),30,FACE if win else WARM)
		_center("La calle está en silencio." if win else "La alfombra calla tus pasos.",Vector2(195,421),13,FACE)
		draw_rect(Rect2(85,457,220,58),Color("#b29369"))
		_center("Volver al hotel",Vector2(195,492),17,BLACK)
