extends Control

const Run = preload("res://escape/escape_run.gd")
const Music = preload("res://game/music.gd")
const ART: Texture2D = preload("res://escape/hotel-tiles.png")
const MAP_CORNER := Vector2(26,144)
const TILE := 26.0
const STICK := Vector2(98,732)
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
var step_left := 0.0
var band := Vector2.ZERO
var touch_id := -2
var last_touch_msec := -999
var route: Array[Vector2i] = []
var requested := Run.NONE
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

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(score)
	add_child(chime)
	bell_sample = _bell_sound()
	_follow_floor()
	queue_redraw()

func _follow_floor() -> void:
	view_player = Vector2(run.player)
	view_enemy = Vector2(run.enemy)
	previous_level = run.level
	if audio_ready:
		score.switch_to("desk" if run.level==0 else "midnight")
	route.clear()
	requested = Run.NONE

func _process(dt: float) -> void:
	if world_dim:
		return
	motion_clock += dt
	notice_for = maxf(0,notice_for-dt)
	var held := band
	if held.length_squared()<.10:
		held = Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	if held.length_squared()>.19:
		_enable_audio()
		if not route.is_empty():
			route.clear()
			requested = Run.NONE
	if run.end_state.is_empty():
		step_left -= dt
		if step_left<=0.0:
			if held.length_squared()>.19:
				run.walk(_dir(held))
				step_left = .136
			elif not route.is_empty():
				var next: Vector2i = route.pop_front()
				if not run.walk(next-run.player):
					route.clear()
					requested = Run.NONE
				step_left = .136
			elif requested != Run.NONE:
				var target := requested
				requested = Run.NONE
				run.interact(target)
	run.tick(minf(dt,.10))
	if run.level != previous_level:
		_follow_floor()
	else:
		var settle := 1.0-exp(-dt*21.0)
		view_player = view_player.lerp(Vector2(run.player),settle)
		view_enemy = view_enemy.lerp(Vector2(run.enemy),1.0-exp(-dt*13.0))
	if seen_event!=run.serial:
		seen_event = run.serial
		_event(run.event)
	queue_redraw()

func _dir(v: Vector2) -> Vector2i:
	return Vector2i(signi(int(signf(v.x))),0) if absf(v.x)>absf(v.y) else Vector2i(0,signi(int(signf(v.y))))

func _from_screen(p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x-MAP_CORNER.x)/TILE),floori((p.y-MAP_CORNER.y)/TILE))

func _motion(v: Vector2) -> void:
	band = ((v-STICK)/49.0).limit_length()

func _unwind_input() -> void:
	band = Vector2.ZERO
	touch_id = -2
	route.clear()
	requested = Run.NONE

func _input(e: InputEvent) -> void:
	if world_dim:
		return
	if e is InputEventKey and not e.echo and e.pressed:
		if e.physical_keycode in [KEY_SPACE,KEY_ENTER]:
			_enable_audio()
			_use()
			get_viewport().set_input_as_handled()
		if e.physical_keycode == KEY_M:
			_toggle_sound()
			get_viewport().set_input_as_handled()
	elif e is InputEventScreenTouch:
		last_touch_msec = Time.get_ticks_msec()
		if e.pressed:
			_press(e.position,e.index)
		elif e.index==touch_id:
			touch_id = -2
			band = Vector2.ZERO
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		last_touch_msec = Time.get_ticks_msec()
		if e.index==touch_id:
			_motion(e.position)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and Time.get_ticks_msec()-last_touch_msec>200:
		if e.pressed:
			_press(e.position,-1)
		elif touch_id==-1:
			touch_id = -2
			band = Vector2.ZERO
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion and touch_id==-1:
		_motion(e.position)

func _press(at: Vector2,id: int) -> void:
	_enable_audio()
	if Rect2(329,39,48,48).has_point(at):
		_toggle_sound()
		return
	if not run.end_state.is_empty():
		if Rect2(85,457,220,58).has_point(at):
			_retry()
		return
	if at.distance_to(STICK)<72.0 and touch_id==-2:
		touch_id = id
		_motion(at)
	elif at.distance_to(ENTER)<61.0:
		_use()
	elif Rect2(MAP_CORNER,Vector2(13*TILE,18*TILE)).has_point(at):
		_approach(_from_screen(at))

func _use() -> void:
	if not run.end_state.is_empty():
		_retry()
		return
	var candidate := run.nearby()
	if candidate!=Run.NONE:
		run.interact(candidate)

func _approach(at: Vector2i) -> void:
	if run.cell(at)=="#":
		return
	var actionable := not run.action_at(at).is_empty()
	if actionable and run.dist(run.player,at)<=1:
		route.clear()
		requested = Run.NONE
		run.interact(at)
		return
	requested = Run.NONE
	if actionable:
		var best: Array[Vector2i] = []
		for dir in Run.DIRECTIONS:
			var option := run.path(run.player,at+dir)
			if not option.is_empty() and (best.is_empty() or option.size()<best.size()):
				best = option
		route = best
		requested = at if not best.is_empty() else Run.NONE
	else:
		route = run.path(run.player,at)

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

func _tile(index: int,position: Vector2,size_ := Vector2(TILE,TILE),tint := Color.WHITE) -> void:
	var src := Rect2(Vector2(float(index%8)*16.0,float(index>>3)*16.0),Vector2(16,16))
	draw_texture_rect_region(ART,Rect2(position,size_),src,tint)

func _copy(contents: String,position: Vector2,size_: int,tint: Color) -> void:
	draw_string(portraits,position,contents,HORIZONTAL_ALIGNMENT_LEFT,-1,size_,tint)

func _center(contents: String,position: Vector2,size_: int,tint: Color) -> void:
	var width := portraits.get_string_size(contents,HORIZONTAL_ALIGNMENT_LEFT,-1,size_).x
	_copy(contents,position-Vector2(width*.5,0),size_,tint)

func _glow_color(cell: Vector2i,lit: bool) -> Color:
	var length := Vector2(cell-run.player).length()
	var step := clampf(1.02-length*.073,.55,1.0)
	var warmth := Color(1.09,1.02,.85) if lit else Color(.82,.94,1.03)
	return Color(warmth.r*step,warmth.g*step,warmth.b*step)

func _map() -> void:
	draw_rect(Rect2(MAP_CORNER-Vector2(6,6),Vector2(TILE*13+12,TILE*18+12)),Color("#30454a"))
	draw_rect(Rect2(MAP_CORNER-Vector2(3,3),Vector2(TILE*13+6,TILE*18+6)),Color("#182a32"))
	for y in range(18):
		for x in range(13):
			var at := Vector2i(x,y)
			var pos := MAP_CORNER+Vector2(at)*TILE
			var kind := run.cell(at)
			var code := (x*7+y*41)%4
			var light := run.is_lit(at)
			var shade := _glow_color(at,light)
			if kind=="#":
				_tile(6+(x*3+y*5)%3,pos,Vector2(TILE,TILE),shade)
				var edge := Color("#739181") if light else Color("#4c6b68")
				if run.cell(at+Vector2i.DOWN)!="#":
					draw_rect(Rect2(pos+Vector2(0,23),Vector2(TILE,2)),edge)
				if run.cell(at+Vector2i.RIGHT)!="#":
					draw_rect(Rect2(pos+Vector2(23,0),Vector2(2,TILE)),edge.darkened(.17))
				if WALL_ART[run.level].has(at):
					_tile(WALL_ART[run.level][at],pos,Vector2(TILE,TILE),shade.lightened(.13))
				continue
			var surface := code
			if run.level==0 and at.y>=12 and at.x<=5:
				surface = 5
			elif run.level==1 and at.y<=5 and at.x<=6:
				surface = 5
			if kind=="C":
				surface = 4
			_tile(surface,pos,Vector2(TILE,TILE),shade)
			match kind:
				"+":
					_tile(10 if run.doors.has(at) else 9,pos,Vector2(TILE,TILE),shade.lightened(.13))
				"H": _tile(11,pos,Vector2(TILE,TILE),shade.lightened(.12))
				"L":
					for radius: float in [27.0,23.0,19.0,15.0]:
						draw_circle(_at(Vector2(at)),radius,Color("#fbc97513"))
					_tile(12,pos,Vector2(TILE,TILE))
				"K":
					if not run.has_key:
						_tile(13,pos,Vector2(TILE,TILE))
				"B":
					_tile(12,pos,Vector2(TILE,TILE),Color("#74776d") if run.spent_bells.has(at) else WARM)
				"P": _tile(14,pos,Vector2(TILE,TILE),FACE if run.power else HONEY)
				"D","E":
					_tile(15 if run.action_at(at)=="exit" else 16,pos,Vector2(TILE,TILE))
				".":
					if (x*17+y*11)%23==0 and at!=run.player and at!=run.enemy:
						_tile(25,pos,Vector2(TILE,TILE),shade)
	if not route.is_empty():
		for i in range(mini(6,route.size())):
			draw_circle(_at(Vector2(route[i])),1.4,Color("#ddc5a366"))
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
		draw_ellipse(ghost+Vector2(0,8),13.0,5.0,Color("#151522"))
		_tile(22 if run.visible_watch else 21,ghost-Vector2(15,21),Vector2(28,30),Color("#ede1c5"))
	draw_ellipse(my_center+Vector2(0,7),12.0,5.0,Color("#1a2929"))
	var sway := -1.0 if view_player.distance_to(Vector2(run.player))>.08 and int(motion_clock*14)%2==0 else 0.0
	_tile(17+(Run.DIRECTIONS.find(run.facing)+4)%4,my_center-Vector2(13,18)+Vector2(0,sway),Vector2(26,28),Color("#c1d9b3") if run.hiding() else Color.WHITE)
	if run.hiding():
		draw_arc(my_center,13,0,TAU,20,Color("#a1c9a884"),1.0)

func _draw() -> void:
	draw_rect(Rect2(0,0,390,844),BLACK)
	draw_rect(Rect2(12,18,366,807),Color("#24343b"),false,1.0)
	draw_line(Vector2(27,99),Vector2(363,99),Color("#53645a"),1.0)
	_copy("HOTEL 13",Vector2(25,77),32,FACE)
	_copy("0%d  /  %s" % [run.level+1,Run.FLOOR_NAMES[run.level]],Vector2(27,121),14,HONEY)
	draw_circle(Vector2(353,64),21,Color("#25363d"))
	_center("×" if quiet else "♪",Vector2(353,71),19,FACE)
	_map()
	draw_line(Vector2(26,635),Vector2(364,635),Color("#42555a"),1.2)
	var goal_text := "Encuentra la llave" if run.level==0 and not run.has_key else ("Sube al vestíbulo" if run.level==0 else ("Devuelve la corriente" if not run.power else "Sal a la calle"))
	_center(notice if notice_for>0 else ("Fuera de la vista" if run.hiding() else goal_text),Vector2(195,662),15,HONEY)
	draw_circle(STICK,54,Color("#26383f"))
	draw_arc(STICK,54,0,TAU,44,Color("#546e6c"),1.3)
	draw_circle(STICK+band*32,24,Color("#6a8578"))
	var action := run.action_at(run.nearby())
	draw_circle(ENTER,54,Color("#b28d62") if not action.is_empty() else Color("#323e43"))
	draw_arc(ENTER,54,0,TAU,44,HONEY if not action.is_empty() else Color("#687977"),1.3)
	var picture: int = {"locked":16,"key":13,"door":9,"shut":10,"bell":12,"power":14,"exit":15}.get(action,15)
	_tile(picture,ENTER-Vector2(18,18),Vector2(36,36),Color.WHITE if not action.is_empty() else Color("#92978a"))
	_center("Mover",STICK+Vector2(0,77),13,FACE)
	var call: String = {"locked":"Cerrado","key":"Recoger","door":"Abrir","shut":"Cerrar","bell":"Tocar","power":"Subir corriente","exit":"Salir"}.get(action,"Actuar")
	_center(call,ENTER+Vector2(0,77),13,FACE)
	if not run.end_state.is_empty():
		draw_rect(Rect2(0,0,390,844),Color("#0c151acb"))
		draw_rect(Rect2(37,315,316,230),Color("#27373d"))
		var win := run.end_state=="escaped"
		_center("Ya estás fuera" if win else "Te encontró",Vector2(195,388),30,FACE if win else WARM)
		_center("La calle está en silencio." if win else "La alfombra calla tus pasos.",Vector2(195,421),13,FACE)
		draw_rect(Rect2(85,457,220,58),Color("#b29369"))
		_center("Volver al hotel",Vector2(195,492),17,BLACK)
