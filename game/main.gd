extends Control

const Shift = preload("res://game/shift.gd")
const Record = preload("res://game/record.gd")
const BlackoutRun = preload("res://game/blackout.gd")
const Music = preload("res://game/music.gd")
const C_INK := Color("#221c21")
const PAPER := Color("#d8bf8c")
const LIGHT := Color("#f1e4c4")
const MUTED := Color("#c1a68d")
const TYPE := Color("#332820")
const DARK := Color("#1c181b")
const AMBER := Color("#e8c89a")
const GREEN := Color("#42635b")
const RED := Color("#80434a")
const PLAIN := Color("#55434a")

var shift := Shift.new()
var blackout := BlackoutRun.new()
var blackout_attempts := 0
var record := Record.DEFAULT.duplicate(true)
var save_path := Record.PATH
var state := "title"
var remaining := 120.0
var practice := false
var rating_changed := false
var selected_shift := 0
var attempts := [0,0,0]
var review_index := 0
var report_saved := false
var clock: Label
var door_motion: Tween
var audio_player: AudioStreamPlayer
var music := Music.new()
var artwork: Dictionary = {}
var document_nodes: Array[Node] = []
var font := SystemFont.new()
var focused_font := SystemFont.new()

func _ready() -> void:
	font.font_names = PackedStringArray(["Menlo", "DejaVu Sans Mono", "monospace"])
	focused_font.font_names = font.font_names
	focused_font.font_weight = 700
	record = Record.read(save_path)
	audio_player = AudioStreamPlayer.new()
	audio_player.name = "Audio"
	add_child(audio_player)
	music.name = "Score"
	add_child(music)
	music.set_enabled(record.sound)
	_title()

func _process(delta: float) -> void:
	if practice or state not in ["arrival","inspect","ledger","feedback"]:
		return
	remaining = maxf(0.0, remaining - delta)
	_sync_music()
	if is_instance_valid(clock):
		var time := ceili(remaining)
		clock.text = "%02d:%02d" % [floori(time / 60.0), time % 60]
	if remaining <= 0.0 and state != "feedback":
		shift.expire()
		_report()

func _sync_music() -> void:
	var cue := "lobby"
	match state:
		"pause": cue = ""
		"report","review","blackout_report": cue = "report"
		"blackout","blackout_feedback","blackout_brief": cue = "midnight"
		"arrival","inspect","ledger","feedback":
			cue = "midnight" if shift.protocol == 2 or (not practice and remaining <= 25.0) else "desk"
	music.switch_to(cue)

func _reset(next: String) -> void:
	if door_motion and door_motion.is_valid():
		door_motion.kill()
	state = next
	_sync_music()
	clock = null
	document_nodes.clear()
	for n in get_children():
		if n != audio_player and n != music:
			remove_child(n)
			n.queue_free()
	_panel(Rect2(0,0,390,844), C_INK)

func _panel(r: Rect2, color: Color) -> ColorRect:
	var node := ColorRect.new()
	node.color = color
	node.position = r.position
	node.size = r.size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	return node

func _label(key: String, value: String, r: Rect2, points: int, color: Color = LIGHT, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, bold: bool = false) -> Label:
	var node := Label.new()
	node.name = key
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.clip_text = true
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.horizontal_alignment = align
	node.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_theme_font_override("font", focused_font if bold else font)
	node.add_theme_font_size_override("font_size", points)
	node.add_theme_color_override("font_color", color)
	add_child(node)
	node.position = r.position
	node.size = r.size
	node.text = value
	return node

func _button(key: String, value: String, r: Rect2, action: Callable, color: Color = PLAIN) -> Button:
	var n := Button.new()
	n.name = key
	n.text = value
	n.position = r.position
	n.size = r.size
	n.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	n.add_theme_font_override("font", focused_font)
	n.add_theme_font_size_override("font_size", 17)
	for flavor in ["normal", "hover", "pressed", "focus"]:
		var border := StyleBoxFlat.new()
		border.bg_color = color if flavor == "normal" else color.lightened(0.13) if flavor == "hover" else color.darkened(0.18)
		border.border_color = AMBER if flavor == "focus" else color.lightened(.20)
		border.set_border_width_all(2)
		border.shadow_size = 3 if flavor == "normal" else 0
		border.shadow_color = DARK
		border.shadow_offset = Vector2(0, 3)
		if flavor == "focus":
			border.draw_center = false
		n.add_theme_stylebox_override(flavor, border)
	n.pressed.connect(action)
	add_child(n)
	return n

func _sprite(file: String, at: Vector2, factor: int = 2) -> TextureRect:
	if not artwork.has(file):
		artwork[file] = load("res://art/%s.png" % file)
	var tex: Texture2D = artwork[file]
	var n := TextureRect.new()
	n.texture = tex
	n.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	n.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	n.position = at
	if tex:
		n.size = tex.get_size() * factor
	add_child(n)
	return n

func _header(value: String, details: bool = false) -> void:
	_panel(Rect2(0,0,390,74), Color("#2b2528"))
	_panel(Rect2(0,70,390,4), Color("#141418"))
	_label("TitleLine", value, Rect2(22,16,233,42), 22, AMBER, HORIZONTAL_ALIGNMENT_LEFT, true)
	if details:
		clock = _label("Clock", "", Rect2(220,18,101,38), 16, AMBER, HORIZONTAL_ALIGNMENT_RIGHT, true)
		_button("Pause", "Ⅱ", Rect2(328,12,48,47), _pause)
		clock.text = "Sin reloj" if practice else "%02d:%02d" % [floori(ceili(remaining) / 60.0), ceili(remaining) % 60]

func _footer() -> void:
	_panel(Rect2(0,784,390,60), Color("#282125"))
	_label("Progress", "Huésped %02d / 08" % (shift.index+1), Rect2(20,797,220,35), 14, MUTED)
	_label("ShiftID", "Turno %02d" % (record.shifts+1), Rect2(247,797,124,35), 14, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

func _title() -> void:
	_reset("title")
	_sprite("exterior", Vector2(0,-95))
	_panel(Rect2(264,0,68,20), Color("#1c1e28"))
	_panel(Rect2(0,462,390,382), C_INK)
	_button("BlackoutStart", "APAGÓN  /  RESCATE", Rect2(20,471,350,56), _blackout_brief, RED)
	_label("ShiftTitle","TURNOS DE RECEPCIÓN",Rect2(24,532,350,20),12,MUTED)
	_shift_tab("Start", 0, 554, func():_launch(0))
	_shift_tab("Shift1", 1, 616, func():_brief(1))
	_shift_tab("Shift2", 2, 678, func():_brief(2))
	_button("Practice", "Práctica: sí" if practice else "Práctica: no", Rect2(20,758,168,50), _toggle_practice, GREEN if practice else PLAIN)
	_button("Settings", "Ajustes", Rect2(215,758,155,50), _settings)

func _blackout_brief() -> void:
	_reset("blackout_brief")
	_header("Apagón")
	_sprite("cab",Vector2(0,74))
	_panel(Rect2(0,74,390,314),Color("#1a171b99"))
	_panel(Rect2(20,389,350,285),PAPER)
	_panel(Rect2(20,389,350,47),Color("#b4976b"))
	_label("BlackoutGoal","Saca a cuatro con vida",Rect2(36,392,318,38),20,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	_label("BlackoutPremise","La alarma está muda. Hay huéspedes atrapados en el ascensor. No todos son personas.",Rect2(36,448,318,60),15,TYPE)
	_label("BlackoutRules","Intercom: dos llamadas. Escalera exterior: un solo uso. Una copia puede calcar la última voz.",Rect2(36,514,318,90),15,TYPE)
	_label("BlackoutLimit","Dos intrusos dentro y el vestíbulo cae.",Rect2(36,612,318,41),14,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	_button("BlackoutBegin","Tomar el control",Rect2(20,694,350,56),_begin_blackout,GREEN)
	_button("BlackoutBack","Volver",Rect2(20,763,350,47),_title)

func _begin_blackout() -> void:
	blackout = BlackoutRun.new()
	if blackout_attempts > 0:
		blackout.prepare_replay(901+blackout_attempts*131)
	blackout_attempts += 1
	_blackout_play()

func _blackout_play() -> void:
	_reset("blackout_feedback" if blackout.submitted else "blackout")
	_header("Apagón")
	_button("Pause","Ⅱ",Rect2(328,12,48,47),_blackout_pause)
	var g := blackout.current()
	_sprite("cab",Vector2(0,74))
	if g.signal in ["live","hand"]:
		_sprite("reflection-%d" % g.sprite,Vector2(228,184))
	if g.signal == "hand":
		_sprite("mirror-hand",Vector2(228,184))
	_sprite("guest-%d" % g.sprite,Vector2(80,188)).name = "BlackoutActor"
	if g.signal == "dark":
		_panel(Rect2(225,181,64,138),Color("#25232c"))
		for i in range(7):
			_panel(Rect2(225,184+i*19,64,2),Color("#39313a"))
	# A breach changes the room for the rest of the run. No flashes required.
	if blackout.breaches:
		_panel(Rect2(0,74,390,293),Color("#701e294b"))
	_panel(Rect2(0,362,390,84),Color("#3a292e"))
	_label("BlackoutGuest",g.name,Rect2(20,369,346,25),16,AMBER,HORIZONTAL_ALIGNMENT_LEFT,true)
	_label("BlackoutLine","«"+g.line+"»",Rect2(20,394,346,44),16,LIGHT)
	for i in range(3):
		_panel(Rect2(20+118*i,458,113,36),Color("#37292f"))
	_label("Rescues","A salvo %d" % blackout.rescued,Rect2(27,459,98,33),13,LIGHT)
	_label("Breaches","Brechas %d/2" % blackout.breaches,Rect2(145,459,100,33),13,AMBER if blackout.breaches else LIGHT)
	_label("IncidentNo","Caso %d/%d" % [blackout.index+1,BlackoutRun.INCIDENTS.size()],Rect2(264,459,100,33),13,LIGHT)
	_panel(Rect2(20,510,350,97),PAPER)
	var message: String = g.detail
	if blackout.certified:
		message = "Intercom: el guardia reconoció su voz. Es de los nuestros." if g.real else "Intercom: la voz sale del ascensor aun con el micrófono desconectado."
	if blackout.submitted:
		message = blackout.verdict
	var has_transcript: bool = not blackout.submitted and g.signal == "dark" and not blackout.previous_line().is_empty()
	_label("RescueEvidence",message,Rect2(34,514,323,55 if has_transcript else 89),15 if has_transcript else 16,TYPE)
	if has_transcript:
		_panel(Rect2(34,572,314,1),Color("#a98f66"))
		_label("LastVoice","Anterior: «"+blackout.previous_line()+"»",Rect2(34,574,314,32),12,TYPE)
	if blackout.submitted:
		_button("BlackoutNext","Siguiente persona",Rect2(20,694,350,61),_blackout_next)
	else:
		var intercom := _button("VerifyVoice","Intercom · %d" % blackout.charges,Rect2(20,623,168,49),_blackout_probe)
		intercom.disabled = not blackout.can_verify()
		var stairs := _button("Stairs","Escalera · %d" % int(blackout.escape_open),Rect2(201,623,169,49),func():_blackout_decide("stairs"))
		stairs.disabled = not blackout.escape_open
		_button("Seal","Denegar",Rect2(20,694,168,61),func():_blackout_decide("deny"),RED)
		_button("Rescue","Abrir",Rect2(201,694,169,61),func():_blackout_decide("open"),GREEN)

func _blackout_probe() -> void:
	if blackout.verify():
		_blackout_play()

func _blackout_decide(action: String) -> void:
	if blackout.decide(action):
		_blackout_play()
		var actor := get_node_or_null("BlackoutActor") as TextureRect
		if actor:
			if record.motion and DisplayServer.get_name() != "headless":
				var retreat := Vector2(-51,4) if action=="stairs" else (Vector2(7,32) if action=="open" else Vector2(0,-14))
				door_motion = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				door_motion.tween_property(actor,"position",actor.position+retreat,.27)
				door_motion.tween_property(actor,"modulate:a",.21,.30)
			else:
				actor.modulate.a = .21

func _blackout_next() -> void:
	blackout.advance()
	if blackout.finished():
		_blackout_report()
	else:
		_blackout_play()

func _blackout_pause() -> void:
	if state not in ["blackout","blackout_feedback"]:
		return
	_reset("pause")
	_header("Apagón en pausa")
	_button("Resume","Continuar rescate",Rect2(40,458,310,64),_blackout_play,GREEN)
	_button("Exit","Volver a recepción",Rect2(40,551,310,60),_title)

func _blackout_report() -> void:
	_reset("blackout_report")
	_header("Fin del apagón")
	_sprite("cab",Vector2(0,74))
	_panel(Rect2(0,74,390,291),Color("#1a171b93"))
	_panel(Rect2(20,403,350,237),PAPER)
	var mark := ""
	var note := ""
	match blackout.ending():
		"clean":
			mark = "Salieron todos"
			note = "El guardia abre la puerta a la policía. Dentro no encuentran a nadie que no deba estar."
		"survived":
			mark = "Amaneció"
			note = "Los huéspedes que sacaste esperan en la acera. La luz vuelve al hotel."
		"breach":
			mark = "Cayó el vestíbulo"
			note = "Al segundo intruso saltaron los cierres. El ascensor ya no se detiene en tu planta."
		_:
			mark = "Quedaron dentro"
			note = "El vestíbulo aguantó, pero no sacaste a cuatro. La cabina se pierde bajo recepción."
	_label("BlackoutEnding",mark,Rect2(36,416,318,48),23,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	_label("BlackoutResult","%d a salvo  /  %d brechas" % [blackout.rescued,blackout.breaches],Rect2(36,474,318,34),16,TYPE)
	_label("BlackoutReport",note,Rect2(36,517,318,105),16,TYPE)
	_button("BlackoutAgain","Volver al apagón",Rect2(20,670,350,58),_begin_blackout,GREEN)
	_button("Reception","Recepción",Rect2(20,745,350,53),_title)

func _shift_tab(key: String, protocol: int, y: int, action: Callable) -> void:
	var book: Dictionary = Shift.PROTOCOLS[protocol]
	var slot: Dictionary = record.slots[protocol]
	var current_mark := "—" if slot.seconds == -1 and slot.best == 0 else "%d/8" % slot.best
	var tab := _button(key,"%02d  %s" % [protocol+1,book.name], Rect2(20,y,350,57), action, GREEN if protocol == 0 else PLAIN)
	tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for style in ["normal","hover","pressed","focus"]:
		(tab.get_theme_stylebox(style) as StyleBoxFlat).content_margin_left = 14
	_label("TabMode%d" % protocol,book.difficulty,Rect2(242,y+5,110,24),13,LIGHT,HORIZONTAL_ALIGNMENT_RIGHT)
	_label("TabBest%d" % protocol,current_mark,Rect2(244,y+29,108,21),12,MUTED,HORIZONTAL_ALIGNMENT_RIGHT)

func _toggle_practice() -> void:
	practice = not practice
	_title()

func _settings() -> void:
	_reset("settings")
	_header("Ajustes")
	_button("Sound", "Sonido: sí" if record.sound else "Sonido: no", Rect2(37,254,316,61), _toggle_sound)
	_button("Motion","Animación: sí" if record.motion else "Animación: no", Rect2(37,343,316,61), _toggle_motion)
	_label("SettingsNote","Sonido controla música y efectos. Las pistas siempre tienen texto. Puedes desactivar el movimiento de las puertas.",Rect2(37,442,316,113),16,MUTED)
	_button("Back","Volver", Rect2(37,661,316,64),_title)

func _toggle_sound() -> void:
	record.sound = not record.sound
	audio_player.stop()
	music.set_enabled(record.sound)
	Record.write(save_path, record)
	_settings()

func _toggle_motion() -> void:
	record.motion = not record.motion
	Record.write(save_path,record)
	_settings()

func _brief(protocol: int) -> void:
	selected_shift = protocol
	var book: Dictionary = Shift.PROTOCOLS[protocol]
	_reset("brief")
	_header("Parte de turno")
	_panel(Rect2(18,165,351,403), DARK)
	_panel(Rect2(23,161,346,403), PAPER)
	_label("ProtocolHeading", book.name, Rect2(42,184,302,63), 28,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	_panel(Rect2(42,258,300,2),Color("#ac8f67"))
	var note: String = book.brief
	if protocol == 2:
		note += "\n\nLos cambios de habitación del relevo siguen contando, pero solo si están firmados."
	_label("ProtocolBrief",note,Rect2(42,267,300,204),18,TYPE)
	_label("ProtocolMode","Práctica sin reloj" if practice else "Turno con reloj",Rect2(42,495,304,42),15,TYPE)
	_button("BeginShift","Entrar a recepción", Rect2(20,628,350,62),_start,GREEN)
	_button("PickOther","Elegir otro turno", Rect2(46,726,298,58),_title)

func _launch(protocol: int) -> void:
	selected_shift = protocol
	_start()

func _start() -> void:
	shift.select_shift(selected_shift)
	if attempts[selected_shift] or record.slots[selected_shift].seconds >= 0:
		shift.seed_roster(record.shifts + attempts[selected_shift] + selected_shift + 1)
	attempts[selected_shift] += 1
	report_saved = false
	rating_changed = false
	remaining = float(shift.practice_limit(practice))
	_arrival(true)

func _cab(g: Dictionary) -> void:
	_sprite("cab", Vector2(0,74))
	if g.shadows:
		_sprite("reflection-%d" % g.sprite, Vector2(228,184))
	if g.hand:
		_sprite("mirror-hand", Vector2(228,184))
	_sprite("guest-%d" % g.sprite, Vector2(80,188))
	_panel(Rect2(0,362,390,15), Color("#17171b"))
	_panel(Rect2(0,364,390,4), Color("#a17861"))
	_panel(Rect2(0,376,390,60), Color("#4b3536"))
	_panel(Rect2(0,435,390,4), Color("#30252c"))
	_label("GuestTop", str(g.name), Rect2(19,378,221,27), 15, AMBER, HORIZONTAL_ALIGNMENT_LEFT, true)
	if shift.protocol == 2:
		_label("ArrivalTime", "Llegó " + _arrival_time(g.arrival), Rect2(231,377,135,28), 14, AMBER, HORIZONTAL_ALIGNMENT_RIGHT, true)
	_label("GuestQuote", "«Mi habitación es la %02d.»" % g.claim, Rect2(19,404,350,29), 17, LIGHT)

func _knock_count(n: int) -> String:
	return "%d golpe%s" % [n,"" if n == 1 else "s"]

func _arrival_time(offset: int) -> String:
	return "23:%02d" % (60 + offset) if offset < 0 else "00:%02d" % offset

func _doors() -> void:
	var lhs := _panel(Rect2(84,166,110,196), Color("#55434e"))
	var rhs := _panel(Rect2(194,166,110,196), Color("#55434e"))
	var seam := _panel(Rect2(192,166,3,196), Color("#b48364"))
	door_motion = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_parallel(true)
	door_motion.tween_property(lhs,"size:x",0.0,.22)
	door_motion.tween_property(rhs,"position:x",304.0,.22)
	door_motion.tween_property(rhs,"size:x",0.0,.22)
	door_motion.tween_property(seam,"position:x",84.0,.22)
	door_motion.chain().tween_callback(
		func():
			for item in [lhs,rhs,seam]:
				if is_instance_valid(item):
					item.queue_free()
	)

func _desk() -> void:
	_panel(Rect2(0,439,390,345), Color("#57433e"))
	for y in [459,491,530,571,627,663,728]:
		_panel(Rect2(0,y,390,2), Color("#5e493f"))
	_footer()

func _paper(key: String, title: String, note := "") -> void:
	_panel(Rect2(24,458,348,157), DARK)
	_panel(Rect2(20,454,348,157), PAPER)
	_panel(Rect2(20,454,348,35), Color("#b4976b"))
	_label(key,title,Rect2(34,455,212,32),18,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	if not note.is_empty():
		_label("SlipNo",note,Rect2(219,456,131,31),13,TYPE,HORIZONTAL_ALIGNMENT_RIGHT)

func _write_slip(g: Dictionary) -> void:
	_paper("SlipTitle","Reserva","N.º %03d" % (24+shift.index))
	_label("GuestName",str(g.name),Rect2(34,491,313,28),21,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	_panel(Rect2(34,522,312,2),Color("#a98f66"))
	_label("RoomTitle","Habitación",Rect2(34,528,133,20),13,TYPE)
	_label("PartyTitle","Huéspedes",Rect2(207,528,133,20),13,TYPE)
	_label("Room","%02d" % g.room,Rect2(34,546,120,31),24,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	_label("Party",str(g.party),Rect2(207,546,122,31),24,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	_label("ExpectedKnocks","Pase de reserva: " + _knock_count(g.knocks),Rect2(34,581,312,20),13,TYPE)

func _arrival(motion := false) -> void:
	_reset("arrival")
	_header("Hotel 13" if not shift.protocol else Shift.PROTOCOLS[shift.protocol].name,true)
	var guest := shift.current()
	_cab(guest)
	_desk()
	var advanced := shift.protocol != 0
	_desk_tab("Close","Reserva",Rect2(20,624,82 if advanced else 101,46),"arrival")
	_desk_tab("Inspect","Espejo",Rect2(108 if advanced else 132,624,78 if advanced else 103,46),"inspect")
	if advanced:
		_desk_tab("Ledger","Parte",Rect2(192,624,71,46),"ledger")
	var knocks := _button("Knocks","Golpes: %d" % guest.heard,Rect2(270 if advanced else 248,624,100 if advanced else 122,46),_hear)
	knocks.add_theme_font_size_override("font_size",13)
	_button("Deny","Denegar", Rect2(20,694,169,61), func():_decide(false), RED)
	_button("Admit","Abrir", Rect2(201,694,169,61), func():_decide(true), GREEN)
	_open_document("arrival")
	if motion and record.motion and DisplayServer.get_name() != "headless":
		_doors()

func _desk_tab(key: String, title: String, rect: Rect2, tab: String) -> void:
	var button := _button(key,title,rect,_open_document.bind(tab))
	button.add_theme_font_size_override("font_size",13)
	button.toggle_mode = true
	var selected := StyleBoxFlat.new()
	selected.bg_color = Color("#77604e")
	selected.border_color = AMBER
	selected.set_border_width_all(2)
	selected.border_width_top = 4
	button.add_theme_stylebox_override("pressed",selected)
	button.add_theme_stylebox_override("hover_pressed",selected)

func _open_document(tab: String) -> void:
	if state not in ["arrival","inspect","ledger"]:
		return
	for pair in [["Close","arrival"],["Inspect","inspect"],["Ledger","ledger"]]:
		var button := get_node_or_null(pair[0]) as Button
		if button:
			button.set_pressed_no_signal(tab == pair[1])
	if tab == state and not document_nodes.is_empty():
		return
	state = tab
	for n in document_nodes:
		remove_child(n)
		n.queue_free()
	document_nodes.clear()
	var start := get_child_count()
	var guest := shift.current()
	match tab:
		"inspect": _draw_inspection(guest)
		"ledger": _draw_ledger(guest)
		_: _write_slip(guest)
	for i in range(start,get_child_count()):
		document_nodes.append(get_child(i))

func _draw_inspection(guest: Dictionary) -> void:
	_paper("EvidenceTitle","El espejo")
	_panel(Rect2(33,494,69,111), Color("#876f56"))
	_panel(Rect2(35,496,65,108), Color("#4f5c5b"))
	if guest.shadows:
		_sprite("reflection-%d" % guest.sprite,Vector2(37,476),2)
	if guest.hand:
		_sprite("mirror-hand",Vector2(37,476),2)
	var detail := "Se refleja una figura. Sus manos quedan por debajo del marco."
	if guest.hand:
		detail = "El huésped tiene las manos abajo. Junto al marco se refleja una mano alzada."
	elif guest.shadows == 0:
		detail = "Se distingue la cabina, pero el espejo no muestra ninguna figura."
	_label("Evidence",detail,Rect2(116,494,231,76),14,TYPE)
	_label("Reference","Reserva: %d huésped" % guest.party,Rect2(116,575,231,23),12,TYPE)

func _draw_ledger(g: Dictionary) -> void:
	_paper("LedgerTitle","Cambios anotados")
	var transfer := "No consta cambio de habitación."
	if g.move:
		transfer = "De la %02d a la %02d.\n%s" % [g.room,g.move,"Firma: N. Vidal" if g.signed else "Sin firma"]
	_label("LedgerTransfer",transfer,Rect2(34,493,310,47),16,TYPE)
	_panel(Rect2(34,545,312,2),Color("#a98f66"))
	if g.rotation:
		_label("LedgerRotation","Desde las 00:00: " + _knock_count(g.rotation) + ".",Rect2(34,550,314,26),15,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
		_label("LedgerHint","Llegó a las " + _arrival_time(g.arrival),Rect2(34,579,314,21),13,TYPE)
	else:
		_label("LedgerHint","Solo cuentan los traslados firmados.",Rect2(34,554,314,39),13,TYPE)

func _hear() -> void:
	if not bool(record.sound):
		return
	var count := int(shift.current().heard)
	var buffer := PackedByteArray()
	var rate := 12000
	var interval := 4000
	buffer.resize(interval * count * 2)
	for j in range(interval * count):
		var k: int = j % interval
		var pulse: float = k / float(rate)
		var sound := sin(TAU * 112.0 * pulse) * exp(-42.0 * pulse) * 0.57
		sound += sin(TAU * 239.0 * pulse) * exp(-63.0 * pulse) * 0.25
		buffer.encode_s16(j * 2,clampi(roundi(sound * 20000.0),-32768,32767))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = rate
	sample.data = buffer
	audio_player.stream = sample
	music.duck(sample.get_length()+.10)
	if DisplayServer.get_name() != "headless":
		audio_player.play()

func _decide(admit: bool) -> void:
	if state not in ["arrival","inspect","ledger"]:
		return
	var verdict := shift.decide(admit)
	if verdict.is_empty():
		return
	_resume_feedback()

func _resume_feedback() -> void:
	var verdict: Dictionary = shift.results.back()
	_reset("feedback")
	var guest := shift.current()
	_header("Decisión", true)
	_cab(guest)
	var outcome := "Correcto" if verdict.correct else ("Debías abrir" if verdict.expected_admit else "Debías denegar")
	_desk()
	_paper("SlipTitle","Resolución")
	_label("Verdict","%s. %s" % [outcome, verdict.reason],Rect2(34,501,310,95),15,TYPE)
	_button("Next","Continuar", Rect2(20,694,350,61), _next, GREEN if verdict.correct else RED)

func _next() -> void:
	shift.advance()
	if shift.finished() or (not practice and remaining <= 0):
		if not shift.finished():
			shift.expire()
		_report()
	else:
		_arrival(true)

func _pause() -> void:
	audio_player.stop()
	var return_to := state
	_reset("pause")
	_header("Turno en pausa")
	_label("PauseText","El tiempo se ha detenido.",Rect2(27,280,336,70),18,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	_button("Resume","Continuar turno", Rect2(40,458,310,64), func():
		if return_to == "feedback":
			_resume_feedback()
		else:
			_arrival()
			_open_document(return_to), GREEN)
	_button("Exit","Volver a recepción", Rect2(40,551,310,60), _title)

func _report() -> void:
	if not report_saved:
		if not practice:
			var elapsed := ceili(float(shift.practice_limit(false)) - remaining)
			rating_changed = Record.track(record,shift.protocol,shift.score,elapsed,false)
			Record.write(save_path,record)
		report_saved = true
	_reset("report")
	_header("Fin del turno")
	_panel(Rect2(0,75,390,124), Color("#35292e"))
	_panel(Rect2(50,102,211,98), Color("#1f2129"))
	_panel(Rect2(61,112,191,85), Color("#37313a"))
	for x in [118,183]:
		_panel(Rect2(x,113,4,81), Color("#5d4c50"))
	_panel(Rect2(307,121,7,78), Color("#9a735b"))
	_panel(Rect2(295,197,54,10), DARK)
	_panel(Rect2(282,105,66,21), Color("#b78d65"))
	_panel(Rect2(20,226,350,411), DARK)
	_panel(Rect2(15,220,350,411), PAPER)
	_panel(Rect2(15,220,350,44), Color("#aa8b64"))
	_label("ReportTitle","Parte de recepción", Rect2(33,225,314,35),18,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	_label("FinalScore","%d / 8" % shift.score, Rect2(33,280,300,74),52,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	var slot: Dictionary = record.slots[shift.protocol]
	var rank := "Mejor: %d/8" % slot.best
	if slot.seconds >= 0:
		rank += " en %ds" % slot.seconds
	var mode := "Práctica · no puntúa" if practice else ("Nueva marca" if rating_changed else "Aciertos")
	_label("Decisions",mode,Rect2(33,354,308,37),16,TYPE)
	_label("BestOfShift",rank,Rect2(33,389,308,27),13,TYPE)
	_panel(Rect2(33,415,304,2), Color("#ac8f67"))
	var note := "No llegaste a tomar ninguna decisión."
	if not shift.results.is_empty():
		var entry: Dictionary = shift.results.back()
		for recent in shift.results:
			if not recent.correct:
				entry = recent
				break
		note = "%s\n%s" % [entry.name,entry.reason]
	_label("ReportNote",note,Rect2(33,427,304,172),15,TYPE)
	_button("Replay","Otra ronda",Rect2(20,655,350,56),_start,GREEN)
	if not shift.results.is_empty():
		_button("Review","Revisar decisiones",Rect2(20,726,182,52),_open_review).add_theme_font_size_override("font_size",14)
	_button("Reception","Recepción",Rect2(228 if not shift.results.is_empty() else 20,726,142 if not shift.results.is_empty() else 350,52),_title)

func _open_review() -> void:
	review_index = 0
	_review_case()

func _review_case() -> void:
	_reset("review")
	_header("Libro de turno")
	var case: Dictionary = shift.results[review_index]
	_panel(Rect2(19,178,353,422),DARK)
	_panel(Rect2(23,174,346,421),PAPER)
	_label("CaseIndex","Caso %02d / %02d" % [review_index+1,shift.results.size()],Rect2(41,193,307,37),15,TYPE)
	_label("CaseName",case.name,Rect2(41,231,304,51),25,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	_panel(Rect2(41,294,304,2),Color("#ac8f67"))
	var picked := "Abrir" if case.admit else "Denegar"
	var expected := "Abrir" if case.expected_admit else "Denegar"
	_label("CaseVerdict","Decidiste: " + picked + "\nCorrecto: " + expected,Rect2(41,306,304,93),16,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	_label("CaseReason",case.reason,Rect2(41,417,304,145),16,TYPE)
	_button("PrevCase","Anterior",Rect2(20,639,167,55),func():_cycle_case(-1)).disabled = review_index == 0
	_button("NextCase","Siguiente",Rect2(203,639,167,55),func():_cycle_case(1)).disabled = review_index+1 == shift.results.size()
	_button("BackReport","Volver al informe",Rect2(20,724,350,56),_report)

func _cycle_case(delta: int) -> void:
	review_index = clampi(review_index + delta,0,shift.results.size()-1)
	_review_case()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and state in ["blackout","blackout_feedback"]:
		music.silence_now()
		call_deferred("_blackout_pause")
	if what == NOTIFICATION_APPLICATION_PAUSED and state in ["arrival","inspect","ledger","feedback"]:
		audio_player.stop()
		music.silence_now()
		call_deferred("_pause")
