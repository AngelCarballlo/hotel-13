extends Control
## A short score attack on the same simulation clock as the board.
## Only distinct, completed maneuvers score; drift, failed air and dry hops do not.

signal retry_requested
signal rewarded(strength: float)

const RUN_SECONDS := 60.0
const FINISH_GRACE := 4.0
const NO_WAVE := -1000000
const SAVE_PATH := "user://surf_arcade.cfg"
const WAVE := 1
const LEFT := 2
const RIGHT := 4
const AIR := 8
const TUBE := 16
const WHITE := Color("f5f4e3")
const GOLD := Color("f4d18c")
const GUIDE_AFTER := 2.5 # Seconds off a wave before the pointer appears.
const GUIDE_CLOSE := 30.0 # Metres: the next crest is near enough to say it is coming.

var wave_at: Callable
## World point of the next wave worth catching, given the rider's position.
var guide_target: Callable
## The camera's forward axis in world space, so the arrow reads on screen.
var view_forward: Callable
var guiding := false
var retry_button: Button
var score := 0
var best := 0
var waves := 0
var started := false
var finished := false
var remaining := RUN_SECONDS
var _save_path: String
var _awarded: Dictionary = {}
var _chain := 0
var _chain_time := 0.0
var _intent_time := 0.0
var _wave_poll := 0.0
var _packet := NO_WAVE
var _ride_hold := 0.0
var _carve_hold := 0.0
var _carve_dir := 0
var _tube_time := 0.0
var _tube_packet := NO_WAVE
var _flight_at := -1.0
var _flight_y := 0.0
var _flight_rise := 0.0
var _flight_packet := NO_WAVE
var _seen_takeoff := -1.0
var _previous_state: StringName
var _safe_top := 0.0
var _note_time := 0.0
var _shown_seconds := -1
var _shown_score := -1
var _shown_chain := -1
var _ribbon := VBoxContainer.new()
var _headline := Label.new()
var _note := Label.new()
var _result := PanelContainer.new()
var _result_title := Label.new()
var _result_details := Label.new()
var _guide := Guide.new()
var _guide_label := Label.new()
var _off_wave := 0.0


## A gold chevron. `angle` is clockwise from straight up, matching screen turns.
class Guide extends Control:
	var angle := 0.0

	func _draw() -> void:
		var shape := PackedVector2Array([Vector2(0, -17), Vector2(15, 11), Vector2(0, 4), Vector2(-15, 11)])
		var outline := PackedVector2Array()
		var fill := PackedVector2Array()
		for point in shape:
			outline.append((point * 1.3).rotated(angle))
			fill.append(point.rotated(angle))
		draw_colored_polygon(outline, Color(0.025, 0.087, 0.10, 0.85))
		draw_colored_polygon(fill, Color("f4d18c"))


func _init(path := SAVE_PATH) -> void:
	_save_path = path


func _ready() -> void:
	name = "ArcadeRun"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_load_best()
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.add_theme_constant_override("separation", 1)
	add_child(_ribbon)
	_format(_headline, 19, WHITE)
	_headline.text = "Arrastra para girar"
	_ribbon.add_child(_headline)
	_format(_note, 14, GOLD)
	_note.text = "Mantén y suelta para saltar"
	_ribbon.add_child(_note)
	_result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color(0.047, 0.123, 0.139, 0.94)
	paper.border_color = Color(0.69, 0.85, 0.78, 0.35)
	paper.set_border_width_all(1)
	paper.set_corner_radius_all(14)
	paper.content_margin_left = 16.0
	paper.content_margin_right = 16.0
	paper.content_margin_top = 12.0
	paper.content_margin_bottom = 12.0
	_result.add_theme_stylebox_override("panel", paper)
	add_child(_result)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 6)
	_result.add_child(stack)
	_format(_result_title, 24, WHITE)
	stack.add_child(_result_title)
	_format(_result_details, 13, Color("b8d5ca"))
	stack.add_child(_result_details)
	retry_button = Button.new()
	retry_button.name = "ArcadeRetry"
	retry_button.text = "Otra manga"
	retry_button.accessibility_name = "Reintentar la manga"
	retry_button.custom_minimum_size.y = 44.0
	var action := StyleBoxFlat.new()
	action.bg_color = Color("bedac9")
	action.set_corner_radius_all(6)
	retry_button.add_theme_stylebox_override("normal", action)
	var hover := action.duplicate() as StyleBoxFlat
	hover.bg_color = WHITE
	retry_button.add_theme_stylebox_override("hover", hover)
	var pressed := action.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("a6c4b8")
	retry_button.add_theme_stylebox_override("pressed", pressed)
	for font in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		retry_button.add_theme_color_override(font, Color("153a3e"))
	retry_button.pressed.connect(func(): retry_requested.emit())
	stack.add_child(retry_button)
	_guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_guide.hide()
	add_child(_guide)
	_format(_guide_label, 15, GOLD)
	_guide_label.hide()
	add_child(_guide_label)
	_result.hide()
	resized.connect(_layout)
	_layout()


func _format(label: Label, font: int, tint: Color) -> void:
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", Color(0.025, 0.087, 0.10, 0.85))
	label.add_theme_constant_override("outline_size", 4)


func place(top: float) -> void:
	_safe_top = top
	_layout()


func _layout() -> void:
	var w := minf(224.0, maxf(120.0, size.x - 132.0))
	_ribbon.position = Vector2((size.x - w) * 0.5, 9.0 + _safe_top)
	_ribbon.size.x = w
	var card_w := minf(260.0, maxf(194.0, size.x - 24.0))
	_result.size.x = card_w
	_result.position = Vector2((size.x - card_w) * 0.5, maxf(_safe_top + 36.0, (size.y - 135.0) * 0.72))
	_guide.position = Vector2(size.x * 0.5, _safe_top + 96.0)
	_guide_label.position = Vector2((size.x - 220.0) * 0.5, _safe_top + 118.0)
	_guide_label.size.x = 220.0


## The HUD does no work except on actual simulation ticks.
## arcade_input_active reports meaningful input, not a held stationary touch.
func advance(dt: float, rider) -> void:
	if finished or dt <= 0.0:
		return
	var intent: bool = rider.arcade_input_active
	var state: StringName = rider.state
	if not started:
		if not intent:
			_previous_state = state
			return
		started = true
		_show_note("Mantén y suelta para saltar", 3.2)
	remaining -= dt
	_intent_time = 0.65 if intent else maxf(0.0, _intent_time - dt)
	_chain_time = maxf(0.0, _chain_time - dt)
	if _chain_time == 0.0 or state == &"wipeout":
		_chain = 0
	if _note_time > 0.0:
		_note_time -= dt
		if _note_time <= 0.0:
			_note.hide()

	var velocity: Vector3 = rider.velocity
	var speed_sq := velocity.x * velocity.x + velocity.z * velocity.z
	var ridden: bool = state == &"surf" and speed_sq > 16.0 and rider.physical_planing > 0.12
	var on_wave: bool = ridden and (rider.wave_energy >= 0.13 or rider.tube_amount >= 0.32)
	# A flight or a fall is not "lost": only calm riding off a wave starts the guide.
	_off_wave = 0.0 if on_wave or state == &"air" or state == &"wipeout" else _off_wave + dt
	_update_guide(rider)
	if remaining > 0.0:
		_score_wave(dt, rider, on_wave)
	_score_tube(dt, rider, on_wave)
	_score_air(rider)
	_previous_state = state
	if remaining <= 0.0:
		var completing: bool = (state == &"air" and _flight_at >= 0.0) or _tube_time > 0.0
		if not completing or remaining <= -FINISH_GRACE:
			_finish()
			return
	_refresh()


func _update_guide(rider) -> void:
	var wanted := _off_wave >= GUIDE_AFTER and remaining > 0.0 and guide_target.is_valid() and view_forward.is_valid()
	if wanted:
		var target: Vector3 = guide_target.call(rider.position)
		var to := Vector3(target.x - rider.position.x, 0.0, target.z - rider.position.z)
		var forward: Vector3 = view_forward.call()
		forward.y = 0.0
		wanted = to.length_squared() > 1.0 and forward.length_squared() > 0.01
		if wanted:
			var distance := to.length()
			to = to.normalized()
			forward = forward.normalized()
			_guide.angle = atan2(to.dot(forward.cross(Vector3.UP)), to.dot(forward))
			_guide.queue_redraw()
			_guide_label.text = "Ahí viene la ola" if distance < GUIDE_CLOSE else "Busca la ola"
			var pulse := 0.72 + 0.28 * sin(_off_wave * 6.0)
			_guide.modulate.a = pulse
			_guide_label.modulate.a = pulse
	guiding = wanted
	_guide.visible = wanted
	_guide_label.visible = wanted


func _score_wave(dt: float, rider, on_wave: bool) -> void:
	if not on_wave or _intent_time <= 0.0:
		# Keep the ridden packet through intentional air; a press may launch
		# between the last grounded tick and the first tick of flight.
		if rider.state != &"air":
			_packet = NO_WAVE
		_wave_poll = 0.0
		_ride_hold = 0.0
		_carve_hold = 0.0
		return
	_wave_poll -= dt
	if _wave_poll <= 0.0 and wave_at.is_valid():
		_wave_poll = 0.25
		var candidate: int = wave_at.call(rider.position)
		if candidate != _packet:
			_ride_hold = 0.0
			_carve_hold = 0.0
			_packet = candidate
	_ride_hold += dt
	if _packet == NO_WAVE or _ride_hold < 0.42:
		return
	if _award(_packet, WAVE, 140, "OLA"):
		waves += 1
	var lean: float = rider.lean
	if absf(lean) < 0.20:
		_carve_hold = 0.0
		return
	var direction := 1 if lean > 0.0 else -1
	if direction != _carve_dir:
		_carve_dir = direction
		_carve_hold = 0.0
	_carve_hold += dt
	if _carve_hold >= 0.40:
		_award(_packet, RIGHT if direction > 0 else LEFT, 90, "GIRO")


func _score_tube(dt: float, rider, on_wave: bool) -> void:
	var inside: bool = on_wave and rider.tube_amount >= 0.35
	if _tube_time == 0.0:
		if not inside or _packet == NO_WAVE or _intent_time <= 0.0 or remaining <= 0.0:
			return
		_tube_packet = _packet
	if inside:
		_tube_time += dt
		return
	if rider.state == &"surf" and _tube_time >= 0.50:
		var points := mini(580, 150 + roundi(_tube_time * 150.0))
		if _award(_tube_packet, TUBE, points, "TUBO LIMPIO"):
			rewarded.emit(1.0)
	_tube_time = 0.0


func _score_air(rider) -> void:
	var launch: Dictionary = rider.last_takeoff
	var launched := float(launch.get("time", -1.0))
	if rider.state == &"air" and launched > _seen_takeoff and remaining > 0.0:
		_seen_takeoff = launched
		if _intent_time > 0.0:
			_flight_at = launched
			_flight_y = (launch.position as Vector3).y
			_flight_rise = 0.0
			_flight_packet = _packet
	if _flight_at < 0.0:
		return
	_flight_rise = maxf(_flight_rise, rider.position.y - _flight_y)
	if rider.state == &"air":
		return
	var landing: Dictionary = rider.last_landing
	var airtime := float(landing.get("time", -1.0)) - _flight_at
	if _previous_state == &"air" and rider.state == &"surf" and landing.get("clean", false) and airtime >= 0.46 and _flight_rise >= 0.75:
		_award(_flight_packet, AIR, mini(500, 140 + roundi(_flight_rise * 28.0 + airtime * 35.0)), "AÉREO LIMPIO")
	_flight_at = -1.0


func _award(packet: int, trick: int, base: int, title: String) -> bool:
	var mask: int = _awarded.get(packet, 0)
	if (mask & trick) != 0:
		return false
	_awarded[packet] = mask | trick
	_chain += 1
	_chain_time = 12.0
	var multiplier := _multiplier()
	var points := multiplier * base
	score += points
	_show_note("%s  +%d" % [title, points], 1.75)
	if _chain == 5 and trick != TUBE:
		rewarded.emit(0.72)
	return true


func _multiplier() -> int:
	return 3 if _chain >= 5 else (2 if _chain >= 3 else 1)


func _show_note(copy: String, seconds: float) -> void:
	_note.text = copy
	_note_time = seconds
	_note.show()


func _refresh() -> void:
	var seconds := maxi(0, ceili(remaining))
	var multiplier := _multiplier()
	if _shown_seconds == seconds and _shown_score == score and _shown_chain == multiplier:
		return
	_shown_seconds = seconds
	_shown_score = score
	_shown_chain = multiplier
	var duration := "%d:%02d" % [floori(seconds / 60.0), seconds % 60]
	_headline.text = "%s  ·  %d pts" % [duration, score]
	if multiplier > 1:
		_headline.text += "  ×%d" % multiplier
	_headline.add_theme_color_override("font_color", GOLD if seconds <= 10 or multiplier > 1 else WHITE)


func _finish() -> void:
	finished = true
	_ribbon.hide()
	guiding = false
	_guide.hide()
	_guide_label.hide()
	var record := score > best
	if record:
		best = score
		_store_best()
		rewarded.emit(0.88)
	_result_title.text = "Nuevo récord" if record else "Fin de manga"
	_result_details.text = "%d pts  ·  Récord %d  ·  %d olas" % [score, best, waves]
	_result.show()


func summary() -> String:
	return "Récord arcade: %d pts" % best if best > 0 else ""


func _load_best() -> void:
	var prefs := ConfigFile.new()
	if prefs.load(_save_path) == OK:
		var value: Variant = prefs.get_value("arcade", "best", 0)
		if value is int:
			best = clampi(value, 0, 1000000)


func _store_best() -> void:
	var prefs := ConfigFile.new()
	prefs.set_value("arcade", "best", best)
	prefs.save(_save_path)
