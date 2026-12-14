extends Node2D

signal retreat
signal receipt_ready(readable: bool)
signal toggle_sound
const Hatch = preload("res://escape/service_hatch/hatch.gd")
const Platform = preload("res://escape/service_hatch/platform.gd")
const ORIGIN := Vector2(32,220)
const TILE := 54.0
const BACK := Rect2(32,87,135,55)
const WAIT := Rect2(32,385,146,52)
const SHADE := Rect2(207,385,146,52)
const RETRY := Rect2(116,478,158,52)
const PLATFORM_BACK := Rect2(32,69,135,66)
const PLATFORM_SOUND := Rect2(222,69,135,66)
const PLATFORM_WAIT := Rect2(32,378,146,66)
const PLATFORM_LEVER := Rect2(207,378,146,66)
const PLATFORM_LEFT := Rect2(95,592,91,66)
const PLATFORM_RIGHT := Rect2(205,592,91,66)
const NO_POINTER := -1
const MOUSE_POINTER := -2
var hatch := Hatch.new()
var platform: Platform
var tap_pointer := NO_POINTER
var tap_target := Rect2()
var motor_player: AudioStreamPlayer
var quiet := false:
	set(value):
		quiet = value
		_sync_motor()
		queue_redraw()
var controls_enabled := true:
	set(enabled):
		controls_enabled = enabled
		if not enabled:
			_cancel_tap()
		_sync_motor()

func _ready() -> void:
	if platform!=null:
		motor_player = AudioStreamPlayer.new()
		motor_player.volume_db = -17.0
		add_child(motor_player)

func motor_audible() -> bool:
	return platform!=null and controls_enabled and not quiet and platform.motor_running()

func _sync_motor() -> void:
	if motor_player==null or DisplayServer.get_name()=="headless":
		return
	if motor_audible():
		if motor_player.stream==null:
			motor_player.stream = _motor_sound()
		if not motor_player.playing:
			motor_player.play()
	elif motor_player.playing:
		motor_player.stop()

func _motor_sound() -> AudioStreamWAV:
	const RATE := 14000
	const FRAMES := int(RATE*0.5)
	var pcm := PackedByteArray()
	pcm.resize(FRAMES*2)
	for i in range(FRAMES):
		var t := float(i)/RATE
		var cycle := sin(TAU*48.0*t)*(0.72+0.20*sin(TAU*8.0*t))
		cycle += .40*sin(TAU*96.0*t)+.18*sin(TAU*144.0*t)
		pcm.encode_s16(i*2,roundi(cycle*4400.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	clip.loop_end = FRAMES
	clip.data = pcm
	return clip

func _input(e: InputEvent) -> void:
	if not controls_enabled or e.device==InputEvent.DEVICE_ID_EMULATION:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_LEFT: _step(Vector2i.LEFT)
			KEY_RIGHT: _step(Vector2i.RIGHT)
			KEY_UP: _step(Vector2i.UP)
			KEY_DOWN: _step(Vector2i.DOWN)
			KEY_SPACE: _wait()
			KEY_E: _secondary()
			KEY_R:
				if platform==null:
					hatch = Hatch.new()
			KEY_ESCAPE: retreat.emit()
			_: return
		_sync_motor()
		_cancel_tap()
		get_viewport().set_input_as_handled()
		queue_redraw()
	elif e is InputEventScreenTouch:
		_point(e.position-position,e.index,e.pressed,e.is_canceled())
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		_point(e.position-position,MOUSE_POINTER,e.pressed)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		_leave_target(e.position-position,e.index)
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseMotion:
		_leave_target(e.position-position,MOUSE_POINTER)

func _cancel_tap() -> void:
	tap_pointer = NO_POINTER
	tap_target = Rect2()

func _leave_target(at: Vector2,who: int) -> void:
	if tap_pointer==who and not tap_target.has_point(at):
		_cancel_tap()

func _target(at: Vector2) -> Rect2:
	var zones := [BACK,WAIT,SHADE,RETRY] if platform==null else [PLATFORM_BACK,PLATFORM_SOUND,PLATFORM_WAIT,PLATFORM_LEVER,PLATFORM_LEFT,PLATFORM_RIGHT]
	for button_area: Rect2 in zones:
		if button_area.has_point(at):
			return button_area
	if Rect2(ORIGIN,Vector2(6,2 if platform==null else 1)*TILE).has_point(at):
		return Rect2(ORIGIN+((at-ORIGIN)/TILE).floor()*TILE,Vector2.ONE*TILE)
	return Rect2()

func _point(at: Vector2,who: int,down: bool,canceled := false) -> void:
	if down and not canceled:
		if tap_pointer==NO_POINTER:
			tap_target = _target(at)
			if tap_target.has_area():
				tap_pointer = who
	elif tap_pointer==who:
		var commit := not canceled and tap_target.has_point(at)
		_cancel_tap()
		if commit:
			_activate(at)

func _activate(at: Vector2) -> void:
	if platform!=null:
		if PLATFORM_BACK.has_point(at):
			retreat.emit()
		elif PLATFORM_SOUND.has_point(at):
			toggle_sound.emit()
		elif PLATFORM_WAIT.has_point(at):
			_wait()
		elif PLATFORM_LEVER.has_point(at):
			_secondary()
		elif PLATFORM_LEFT.has_point(at) or PLATFORM_RIGHT.has_point(at):
			platform.step(1 if PLATFORM_RIGHT.has_point(at) else -1)
		else:
			platform.step(floori((at.x-ORIGIN.x)/TILE)-platform.position)
		_sync_motor()
		queue_redraw()
		return
	if BACK.has_point(at):
		retreat.emit()
	elif RETRY.has_point(at):
		if platform==null and (hatch.exposed or hatch.finished):
			hatch = Hatch.new()
	elif WAIT.has_point(at):
		_wait()
	elif SHADE.has_point(at):
		_secondary()
	else:
		var cell := Vector2i(((at-ORIGIN)/TILE).floor())
		_step(cell-hatch.position)
	queue_redraw()

func _wait() -> void:
	if platform==null:
		hatch.wait()
	else:
		platform.wait()

func _secondary() -> void:
	if platform==null:
		hatch.shade(hatch.position+Vector2i.RIGHT)
	else:
		platform.pull()

func _step(direction: Vector2i) -> void:
	if platform!=null:
		if direction.y==0:
			platform.step(direction.x)
		return
	if hatch.step(direction) and hatch.finished:
		receipt_ready.emit(hatch.rubbing)

func button(rect: Rect2, label: String, enabled := true) -> void:
	draw_rect(rect,Color("#344944") if enabled else Color("#252f33"))
	draw_rect(rect,Color("#b9a57a") if enabled else Color("#576462"),false,1)
	draw_string(ThemeDB.fallback_font,rect.position+Vector2(12,33),label,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("#e0d4b8"))

func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(-position,get_viewport_rect().size),Color("#142228"))
	if platform!=null:
		button(PLATFORM_BACK,"Habitación 13")
		button(PLATFORM_SOUND,"Silencio · M" if quiet else "Sonido sí · M")
		_draw_platform(font)
		return
	button(BACK,"Habitación 13")
	draw_string(font,Vector2(32,182),"Postigo de servicio",HORIZONTAL_ALIGNMENT_LEFT,-1,26,Color("#d4d7bf"))
	for y in range(2):
		for x in range(6):
			var cell := Vector2i(x,y)
			var box := Rect2(ORIGIN+Vector2(cell)*TILE,Vector2.ONE*TILE).grow(-2.0)
			draw_rect(box,Color("#38504b") if y==1 else Color("#46575c"))
			if y==1:
				for line in [12,25,38]:
					draw_line(box.position+Vector2(5,line),box.position+Vector2(45,line),Color("#49645b"),1)
			if cell in Hatch.GATES:
				var light := hatch.lit(cell)
				draw_rect(box.grow(-5),Color("#a87d45") if light else Color("#293b40"))
				for k in range(3):
					draw_line(box.position+Vector2(10+k*13,8),box.position+Vector2(10+k*13,42),Color("#ecc88d") if light else Color("#567075"),2)
				if hatch.closed_ahead(cell):
					draw_line(box.position+Vector2(4,4),box.end-Vector2(4,4),Color("#bc7e6a"),3)
			if hatch.position==cell:
				draw_circle(box.get_center(),9,Color("#f4d184"))
	# Only the two landings join the covered lane.
	for x in [0,5]:
		draw_rect(Rect2(ORIGIN+Vector2(x*TILE+16,50),Vector2(22,8)),Color("#849779"))
	for x in range(1,5):
		draw_rect(Rect2(ORIGIN+Vector2(x*TILE,51),Vector2(TILE,6)),Color("#142228"))
	var adjacent := hatch.position+Vector2i.RIGHT
	button(WAIT,"Esperar",not hatch.finished)
	button(SHADE,"Cubrir luz",not hatch.finished and hatch.rubbing and hatch.lit(adjacent))
	if hatch.exposed or hatch.finished:
		button(RETRY,"Volver a intentar")
	if hatch.finished:
		draw_rect(Rect2(36,560,318,90),Color("#233139"))
		draw_rect(Rect2(53,578,36,45),Color("#d7c399") if hatch.rubbing else Color("#817870"))
		if hatch.rubbing:
			draw_string(font,Vector2(60,609),"13",HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color("#433130"))
		else:
			draw_line(Vector2(60,593),Vector2(82,611),Color("#554b46"),5)
		draw_string(font,Vector2(105,606),"Calco intacto" if hatch.rubbing else "Calco velado",HORIZONTAL_ALIGNMENT_LEFT,-1,19,Color("#e0d4b8"))

func _draw_platform(font: Font) -> void:
	var light := Color("#ebcb86")
	var faded := Color("#b4bfae")
	var red := Color("#e6a180")
	draw_string(font,Vector2(32,169),"Andén de servicio",HORIZONTAL_ALIGNMENT_LEFT,-1,26,Color("#d4d7bf"))
	var motor := platform.motor_running()
	var status := "Llegada · "+platform.clock() if platform.finished else platform.clock()+"  /  "+("Motor en marcha" if motor else "Motor en silencio")
	draw_string(font,Vector2(33,201),status,HORIZONTAL_ALIGNMENT_LEFT,-1,15,light if motor else faded)
	for x in 6:
		var box := Rect2(ORIGIN+Vector2(x*TILE,0),Vector2.ONE*TILE).grow(-2.0)
		draw_rect(box,Color("#3a4d47") if x<=1 else Color("#3d4d53"))
		for y in [10,23,36]:
			draw_line(box.position+Vector2(5,y),box.position+Vector2(45,y),Color("#526562"),1)
		if x==1:
			draw_rect(Rect2(box.position+Vector2(18,9),Vector2(15,9)),Color("#988066"))
			draw_line(box.position+Vector2(26,12),box.position+Vector2(35,5),light,2)
		if x==2:
			if not platform.opened:
				for k in 3:
					draw_line(box.position+Vector2(9+k*14,6),box.position+Vector2(9+k*14,45),Color("#c1ab82"),2)
			elif platform.alert>0 and not platform.finished:
				draw_rect(box.grow(-5),Color("#794b45"))
				draw_circle(box.get_center(),9,red,false,2)
		if x==5:
			draw_rect(Rect2(box.position+Vector2(18,7),Vector2(19,15)),light)
			draw_line(box.position+Vector2(22,13),box.position+Vector2(32,13),Color("#77624b"),1)
			draw_line(box.position+Vector2(22,17),box.position+Vector2(30,17),Color("#77624b"),1)
		if x==platform.position:
			draw_circle(box.get_center()+Vector2(0,8),8,light)
	for y in [287,312]:
		draw_line(Vector2(32,y),Vector2(355,y),Color("#718283"),2)
	for x in range(43,355,24):
		draw_line(Vector2(x,281),Vector2(x,319),Color("#425957"),5)
	# The freight car occupies the rail visually; its amber lamp reinforces the motor state.
	var car := Rect2(139,291,210,41)
	draw_rect(car,Color("#26383b"))
	draw_rect(car,Color("#56696a"),false,1)
	draw_line(car.position+Vector2(7,7),car.position+Vector2(199,7),Color("#71807b"),2)
	draw_rect(Rect2(264,300,67,24),Color("#34494a"))
	for x in [166,192,292,319]:
		draw_circle(Vector2(x,334),7,Color("#101b20"))
		draw_circle(Vector2(x,334),3,Color("#657777"))
	draw_circle(Vector2(143,309),3,light if motor else Color("#675d4e"))
	if platform.finished:
		_draw_wagon_document(font,light,faded,red)
		return
	button(PLATFORM_WAIT,"Esperar")
	button(PLATFORM_LEVER,"Tirar palanca",platform.position==1 and not platform.opened)
	for index in 2:
		var box := PLATFORM_LEFT if index==0 else PLATFORM_RIGHT
		button(box,"",platform.position>0 if index==0 else platform.position<5)
		var mid := box.get_center()
		var dir := -1.0 if index==0 else 1.0
		draw_polyline(PackedVector2Array([mid+Vector2(-dir*4.0,-10),mid+Vector2(dir*6.0,0),mid+Vector2(-dir*4.0,10)]),faded,2,true)
	if not platform.notice.is_empty():
		draw_string(font,Vector2(32,475),platform.notice,HORIZONTAL_ALIGNMENT_LEFT,-1,15,red if platform.alert>0 else faded)
	elif not platform.opened:
		draw_string(font,Vector2(32,475),"La palanca da un golpe de metal.",HORIZONTAL_ALIGNMENT_LEFT,-1,15,faded)


func _draw_wagon_document(font: Font, light: Color, faded: Color, red: Color) -> void:
	var flap := Rect2(264,300,67,24)
	if platform.flap_open:
		draw_rect(flap,Color("#162026"))
		draw_rect(Rect2(278,305,31,16),Color("#c8b486"))
		if platform.alert>0:
			draw_circle(Vector2(327,303),5,red)
	button(PLATFORM_WAIT,"Cubrirte" if platform.flap_open else "Calcar destino",
		platform.alert>0 if platform.flap_open else platform.evidence==0)
	button(PLATFORM_LEVER,"Copiar firma" if platform.flap_open else "Abrir ventanilla",platform.evidence<2)
	draw_string(font,Vector2(32,475),platform.notice if not platform.notice.is_empty() else "La firma está dentro de la ventanilla.",
		HORIZONTAL_ALIGNMENT_LEFT,-1,15,red if platform.alert>0 else faded)
	draw_rect(Rect2(36,501,318,93),Color("#233139"))
	draw_string(font,Vector2(53,533),"Etiqueta · Vagón 06",HORIZONTAL_ALIGNMENT_LEFT,-1,19,light)
	if platform.evidence>0:
		draw_rect(Rect2(52,548,287,29),Color("#c8b486"))
		draw_string(font,Vector2(62,568),"MUELLE NORTE  /  A. LAGO" if platform.evidence==2 else "MUELLE NORTE",
			HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("#162026"))
