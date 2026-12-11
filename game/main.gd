extends Control

const Shift = preload("res://game/shift.gd")
const Record = preload("res://game/record.gd")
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
var record := Record.DEFAULT.duplicate()
var save_path := Record.PATH
var state := "title"
var remaining := 120.0
var report_saved := false
var clock: Label
var door_motion: Tween
var audio_player: AudioStreamPlayer
var artwork: Dictionary = {}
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
	_title()

func _process(delta: float) -> void:
	if state != "arrival" and state != "inspect" and state != "feedback":
		return
	remaining = maxf(0.0, remaining - delta)
	if is_instance_valid(clock):
		var time := ceili(remaining)
		clock.text = "%02d:%02d" % [floori(time / 60.0), time % 60]
	if remaining <= 0.0 and state != "feedback":
		shift.expire()
		_report()

func _reset(next: String) -> void:
	if door_motion and door_motion.is_valid():
		door_motion.kill()
	state = next
	clock = null
	for n in get_children():
		if n != audio_player:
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
		clock = _label("Clock", "02:00", Rect2(247,18,70,38), 16, AMBER, HORIZONTAL_ALIGNMENT_CENTER, true)
		_button("Pause", "Ⅱ", Rect2(328,12,48,47), _pause)
		clock.text = "%02d:%02d" % [floori(ceili(remaining) / 60.0), ceili(remaining) % 60]

func _footer() -> void:
	_panel(Rect2(0,784,390,60), Color("#282125"))
	_label("Progress", "Huésped %02d / 08" % (shift.index+1), Rect2(20,797,220,35), 14, MUTED)
	_label("ShiftID", "Turno %02d" % (record.shifts+1), Rect2(247,797,124,35), 14, MUTED, HORIZONTAL_ALIGNMENT_RIGHT)

func _title() -> void:
	_reset("title")
	_sprite("exterior", Vector2.ZERO)
	_label("ShiftTitle", "Turno de noche", Rect2(25,612,340,44), 24, AMBER, HORIZONTAL_ALIGNMENT_CENTER, true)
	_button("Start", "Empezar turno", Rect2(48,677,294,56), _start, GREEN)
	_button("Sound", "Sonido: sí" if record.sound else "Sonido: no", Rect2(80,755,230,46), _toggle_sound)

func _toggle_sound() -> void:
	record.sound = not record.sound
	audio_player.stop()
	Record.write(save_path, record)
	_title()

func _start() -> void:
	shift.start()
	report_saved = false
	remaining = 120.0
	_arrival(true)

func _cab(g: Dictionary) -> void:
	_sprite("cab", Vector2(0,74))
	if g.shadows:
		_sprite("reflection-%d" % shift.index, Vector2(228,184))
	if g.hand:
		_sprite("mirror-hand", Vector2(228,184))
	_sprite("guest-%d" % shift.index, Vector2(80,188))
	_panel(Rect2(0,362,390,15), Color("#17171b"))
	_panel(Rect2(0,364,390,4), Color("#a17861"))
	_panel(Rect2(0,376,390,60), Color("#4b3536"))
	_panel(Rect2(0,435,390,4), Color("#30252c"))
	_label("GuestTop", str(g.name), Rect2(19,378,350,27), 15, AMBER, HORIZONTAL_ALIGNMENT_LEFT, true)
	_label("GuestQuote", "«Mi habitación es la %02d.»" % g.claim, Rect2(19,404,350,29), 17, LIGHT)

func _doors() -> void:
	var lhs := _panel(Rect2(84,166,110,196), Color("#55434e"))
	var rhs := _panel(Rect2(194,166,110,196), Color("#55434e"))
	var seam := _panel(Rect2(192,166,3,196), Color("#b48364"))
	door_motion = create_tween().set_parallel(true)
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

func _write_slip(g: Dictionary, feedback := "") -> void:
	_panel(Rect2(0,439,390,345), Color("#57433e"))
	for y in [459,491,530,571,627,663,728]:
		_panel(Rect2(0,y,390,2), Color("#5e493f"))
	_panel(Rect2(25,462,341,199), DARK)
	_panel(Rect2(20,458,341,198), PAPER)
	_panel(Rect2(20,458,341,40), Color("#b4976b"))
	_label("SlipTitle","Reserva", Rect2(36,460,200,34), 21, TYPE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_label("SlipNo","N.º %03d" % (24+shift.index), Rect2(220,461,125,34), 14, TYPE, HORIZONTAL_ALIGNMENT_RIGHT)
	_label("GuestName",str(g.name), Rect2(36,503,302,33), 23, TYPE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_panel(Rect2(36,540,308,2), Color("#a98f66"))
	_label("RoomTitle","Habitación",Rect2(36,547,133,25), 14, TYPE)
	_label("PartyTitle","Huéspedes",Rect2(211,547,133,25), 14, TYPE)
	_label("Room", "%02d" % g.room, Rect2(36,563,120,36), 25, TYPE, HORIZONTAL_ALIGNMENT_LEFT, true)
	_label("Party", str(g.party), Rect2(211,563,122,36), 25, TYPE, HORIZONTAL_ALIGNMENT_LEFT, true)
	if feedback.is_empty():
		_label("ExpectedKnocks","Pase: %d golpes" % g.knocks, Rect2(36,597,308,17), 12, TYPE)
		_button("Inspect","Ver espejo", Rect2(27,615,154,47), _inspect)
		_button("Knocks","Oír: %d golpes" % g.heard, Rect2(205,615,149,47), _hear)
	else:
		_panel(Rect2(23,587,334,67), PAPER)
		_label("Verdict",feedback, Rect2(34,589,309,59), 13, TYPE)
	_footer()

func _arrival(motion := false) -> void:
	_reset("arrival")
	_header("Hotel 13", true)
	var guest := shift.current()
	_cab(guest)
	_write_slip(guest)
	_button("Deny","Denegar", Rect2(20,694,169,61), func():_decide(false), RED)
	_button("Admit","Abrir", Rect2(201,694,169,61), func():_decide(true), GREEN)
	if motion and DisplayServer.get_name() != "headless":
		_doors()

func _inspect() -> void:
	var guest := shift.current()
	_reset("inspect")
	_header("Inspección", true)
	_cab(guest)
	_panel(Rect2(20,456,350,206), DARK)
	_panel(Rect2(16,451,350,206), PAPER)
	_panel(Rect2(16,451,350,35), Color("#b4976b"))
	_label("EvidenceTitle","El espejo",Rect2(34,454,300,29),17,TYPE,HORIZONTAL_ALIGNMENT_LEFT,true)
	_panel(Rect2(33,490,93,158), Color("#4f5c5b"))
	if guest.shadows:
		_sprite("reflection-%d" % shift.index,Vector2(34,491), 2)
	if guest.hand:
		_sprite("mirror-hand",Vector2(34,491),2)
	var detail := "Se refleja una figura. Sus manos quedan por debajo del marco."
	if guest.hand:
		detail = "Se refleja una figura. Junto al marco hay una mano alzada. El huésped mantiene las manos abajo."
	elif guest.shadows == 0:
		detail = "Se distingue la cabina, pero el espejo no muestra ninguna figura."
	_label("Evidence",detail,Rect2(139,493,209,127),15,TYPE)
	_label("Reference", "Reserva: %d huésped" % guest.party, Rect2(139,621,212,30), 13, TYPE)
	_button("Close","Volver al mostrador", Rect2(20,696,350,58), func():_arrival())
	_footer()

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
	audio_player.play()

func _decide(admit: bool) -> void:
	if state != "arrival":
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
	var outcome := "Correcto" if verdict.correct else "No encajaba"
	_write_slip(guest, "%s. %s" % [outcome, verdict.reason])
	_button("Next","Continuar", Rect2(20,694,350,61), _next, GREEN if verdict.correct else RED)

func _next() -> void:
	shift.advance()
	if shift.finished() or remaining <= 0:
		if not shift.finished():
			shift.expire()
		_report()
	else:
		_arrival(true)

func _pause() -> void:
	var return_to := state
	_reset("pause")
	_header("Turno en pausa")
	_label("PauseText","El tiempo se ha detenido.",Rect2(27,280,336,70),18,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	_button("Resume","Continuar turno", Rect2(40,458,310,64), func():
		if return_to == "inspect":
			_inspect()
		elif return_to == "feedback":
			_resume_feedback()
		else:
			_arrival(), GREEN)
	_button("Exit","Volver a recepción", Rect2(40,551,310,60), _title)

func _report() -> void:
	if not report_saved:
		record.best = maxi(record.best, shift.score)
		record.shifts = mini(2147483647, record.shifts + 1)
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
	_label("Decisions","Aciertos | Récord: %d" % record.best, Rect2(33,358,308,44),16,TYPE)
	_panel(Rect2(33,415,304,2), Color("#ac8f67"))
	var note := "No llegaste a tomar ninguna decisión."
	if not shift.results.is_empty():
		var entry: Dictionary = shift.results.back()
		for recent in shift.results:
			if not recent.correct:
				entry = recent
				break
		note = "%s\n%s" % [entry.name,entry.reason]
	_label("ReportNote",note,Rect2(33,424,304,188),15,TYPE)
	_button("Replay","Repetir turno",Rect2(20,668,350,62),_start,GREEN)
	_button("Reception","Volver a recepción",Rect2(63,754,264,52),_title)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and (state == "arrival" or state == "inspect" or state == "feedback"):
		call_deferred("_pause")
