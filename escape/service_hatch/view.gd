extends Node2D

signal retreat
signal receipt_ready(readable: bool)
const Hatch = preload("res://escape/service_hatch/hatch.gd")
const ORIGIN := Vector2(32,220)
const TILE := 54.0
const BACK := Rect2(32,87,135,55)
const WAIT := Rect2(32,385,146,52)
const SHADE := Rect2(207,385,146,52)
const RETRY := Rect2(116,478,158,52)
const NO_POINTER := -1
const MOUSE_POINTER := -2
var hatch := Hatch.new()
var tap_pointer := NO_POINTER
var tap_target := Rect2()
var controls_enabled := true:
	set(enabled):
		controls_enabled = enabled
		if not enabled:
			_cancel_tap()

func _input(e: InputEvent) -> void:
	if not controls_enabled or e.device==InputEvent.DEVICE_ID_EMULATION:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.physical_keycode:
			KEY_LEFT: _step(Vector2i.LEFT)
			KEY_RIGHT: _step(Vector2i.RIGHT)
			KEY_UP: _step(Vector2i.UP)
			KEY_DOWN: _step(Vector2i.DOWN)
			KEY_SPACE: hatch.wait()
			KEY_E: hatch.shade(hatch.position+Vector2i.RIGHT)
			KEY_R: hatch = Hatch.new()
			KEY_ESCAPE: retreat.emit()
			_: return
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
	for button_area: Rect2 in [BACK, WAIT, SHADE, RETRY]:
		if button_area.has_point(at):
			return button_area
	if Rect2(ORIGIN,Vector2(6,2)*TILE).has_point(at):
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
	if BACK.has_point(at):
		retreat.emit()
	elif RETRY.has_point(at) and (hatch.exposed or hatch.finished):
		hatch = Hatch.new()
	elif WAIT.has_point(at):
		hatch.wait()
	elif SHADE.has_point(at):
		hatch.shade(hatch.position+Vector2i.RIGHT)
	else:
		var cell := Vector2i(((at-ORIGIN)/TILE).floor())
		_step(cell-hatch.position)
	queue_redraw()

func _step(direction: Vector2i) -> void:
	if hatch.step(direction) and hatch.finished:
		receipt_ready.emit(hatch.rubbing)

func button(rect: Rect2, label: String, enabled := true) -> void:
	draw_rect(rect,Color("#344944") if enabled else Color("#252f33"))
	draw_rect(rect,Color("#b9a57a") if enabled else Color("#576462"),false,1)
	draw_string(ThemeDB.fallback_font,rect.position+Vector2(12,33),label,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("#e0d4b8"))

func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(-position,get_viewport_rect().size),Color("#142228"))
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
