extends CanvasLayer
## UI owns only touches which began on the HUD. The controller reads _unhandled_input.

signal paused_toggled(value: bool)
signal zoom_changed(factor: float)
signal restart_requested
signal muted_toggled(value: bool)
signal wave_requested(kind: StringName, side: int)
signal repeat_requested
signal light_changed(index: int)
signal board_selected(kind: StringName)

const FIRST_RIDE := preload("res://ui/first_ride_hints.gd")
const Readout := preload("res://ui/ride_readout.gd")
const Picker := preload("res://ui/wave_picker.gd")
const LIGHTS := ["Atlántico", "Tarde dorada", "Hora azul"]
const PREFS := "user://surf_settings.cfg"
const AdaptiveScale := preload("res://ui/adaptive_scale.gd")
const BOARD_NAMES := {
	&"shortboard": "Shortboard",
	&"longboard": "Longboard",
	&"fish": "Fish",
	&"gun": "Gun"
}
# Indexed detents make reversing a tap exact, even at the shortened last step.
const ZOOM_DEFAULT := 3
const ZOOM_LAST := 17
const PEARL := Color("ebf2e7")
const FOAM := Color("bad3c5")
const INK := Color("123239")

class PauseButton extends Button:
	func _draw() -> void:
		var center := size * 0.5
		var alpha := 0.66 if is_hovered() or has_focus() else 0.40
		draw_circle(center, 16, Color(0.045, 0.105, 0.115, alpha), true, -1.0, true)
		draw_arc(center, 15.8, 0, TAU, 48, Color(0.93, 0.98, 0.93, 0.49), 1.0, true)
		for x in [-3.0, 3.0]:
			draw_line(center + Vector2(x, -5.0), center + Vector2(x, 5.0), Color("f4f6e8"), 2.4, true)

var host := Control.new()
var pause_button := PauseButton.new()
var shade := ColorRect.new()
var panel := PanelContainer.new()
var home := VBoxContainer.new()
var settings := VBoxContainer.new()
var heading := Label.new()
var _eyebrow := Label.new()
var closer_button: Button
var farther_button: Button
var zoom_label := Label.new()
var zoom_index := ZOOM_DEFAULT
var zoom_factor: float:
	get: return minf(3.0, (55 + zoom_index * 15) / 100.0)
var mute_button: Button
var graphics_button: Button
var board_button: Button
var fps_button: Button
var touch_owner: Button
var touch_id := -1
var muted := false
var modest := false
var compact_profile := OS.has_feature("web") or OS.has_feature("mobile") or "--compact" in OS.get_cmdline_user_args()
var auto_resolution := compact_profile
var board: StringName = &"shortboard"
var cap := 60
var adaptive := AdaptiveScale.new()
var _adaptive_active := false
var buttons: Array[Button] = []
var pause_guide := ""
var practice_enabled := false
var light_index := 0
var light_button: Button
var show_data := false
var readout: Readout
var _data_button: Button
var wave_picker: Picker
var _beach_button: Button
var _repeat: Button
var _beach_ready := false
var _guide_page: VBoxContainer
var preference_file := PREFS
var first_ride: FIRST_RIDE

func _init(path: String = PREFS) -> void:
	preference_file = path

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(host)
	first_ride = FIRST_RIDE.new(preference_file)
	host.add_child(first_ride)
	pause_button.name = "PauseButton"
	pause_button.flat = true
	pause_button.focus_mode = Control.FOCUS_ALL
	pause_button.accessibility_name = "Pausa"
	var blank := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus"]:
		pause_button.add_theme_stylebox_override(state, blank)
	pause_button.mouse_entered.connect(pause_button.queue_redraw)
	pause_button.mouse_exited.connect(pause_button.queue_redraw)
	pause_button.pressed.connect(func(): set_paused(true))
	host.add_child(pause_button)
	buttons.append(pause_button)
	shade.color = Color(0.028, 0.083, 0.09, 0.36)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	host.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var paper := box(Color("092a32f7"), 18)
	paper.set_border_width_all(1)
	paper.border_color = Color(0.72, 0.85, 0.80, 0.24)
	paper.content_margin_left = 20
	paper.content_margin_right = 20
	paper.content_margin_top = 15
	paper.content_margin_bottom = 15
	panel.add_theme_stylebox_override("panel", paper)
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 4)
	panel.add_child(stack)
	_eyebrow.text = "PLAYA DE LA AGUJA     /     SESIÓN LIBRE"
	_eyebrow.add_theme_color_override("font_color", Color("f5c48d"))
	_eyebrow.add_theme_font_size_override("font_size", 10)
	stack.add_child(_eyebrow)
	heading.add_theme_font_size_override("font_size", 27)
	heading.add_theme_color_override("font_color", PEARL)
	stack.add_child(heading)
	stack.add_child(home)
	stack.add_child(settings)
	add_action(home, "Resume", "Continuar", func(): set_paused(false), true)
	var camera_row := HBoxContainer.new()
	home.add_child(camera_row)
	closer_button = add_action(camera_row, "CameraCloser", "Acercar", _step_zoom.bind(-1))
	closer_button.accessibility_name = "Acercar cámara"
	closer_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zoom_label.add_theme_color_override("font_color", FOAM)
	zoom_label.add_theme_font_size_override("font_size", 13)
	zoom_label.custom_minimum_size.x = 62
	zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	camera_row.add_child(zoom_label)
	farther_button = add_action(camera_row, "CameraFarther", "Alejar", _step_zoom.bind(1))
	farther_button.accessibility_name = "Alejar cámara"
	farther_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var options: Control = home
	if practice_enabled:
		readout = Readout.new()
		host.add_child(readout)
		wave_picker = Picker.new()
		stack.add_child(wave_picker)
		wave_picker.build(self)
		wave_picker.chosen.connect(_start_wave)
		var surf_row := HBoxContainer.new()
		home.add_child(surf_row)
		add_action(surf_row, "Practice", "Coger una ola", show_waves).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_repeat = add_action(surf_row, "Repeat", "Repetir", _repeat_wave)
		_repeat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_repeat.hide()
		_beach_button = add_action(host, "QuickSurf", "Coger una ola", show_waves)
		_beach_button.focus_mode = Control.FOCUS_NONE
		_beach_button.icon = preload("res://ui/mark.svg")
		_beach_button.expand_icon = true
		_beach_button.add_theme_constant_override("icon_max_width", 32)
		_beach_button.add_theme_constant_override("h_separation", 6)
		_beach_button.add_theme_stylebox_override("normal", box(Color("103740ef"), 22))
		_beach_button.add_theme_stylebox_override("hover", box(Color("195258"), 22))
		_beach_button.add_theme_stylebox_override("pressed", box(Color("266568"), 22))
		_beach_button.hide()
		options = HBoxContainer.new()
		home.add_child(options)
	add_action(options, "Settings", "Ajustes", show_settings.bind(true)).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_action(home, "Restart", "Volver a la playa", _restart)
	if pause_guide.is_empty():
		add_action(home, "ResetHints", "Volver a ver las pistas", _replay_hints)
	else:
		_guide_page=VBoxContainer.new()
		stack.add_child(_guide_page)
		_guide_page.hide()
		var guide:=Label.new()
		guide.text=pause_guide
		guide.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		guide.add_theme_font_size_override("font_size",13)
		_guide_page.add_child(guide)
		var back:=add_action(_guide_page,"Back","Volver",func(): show_settings(false))
		guide.add_theme_color_override("font_color", PEARL)
		var help := add_action(options, "Guide", "Cómo surfear", func():
			home.hide()
			_guide_page.show()
			heading.text = "Cómo surfear"
			back.grab_focus())
		help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var audio_row: Control = settings
	if practice_enabled:
		audio_row = HBoxContainer.new()
		settings.add_child(audio_row)
	mute_button = add_action(audio_row, "Mute", "", _toggle_audio)
	fps_button = add_action(audio_row, "Cap", "", _toggle_cap)
	if practice_enabled:
		mute_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fps_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var view_row := HBoxContainer.new()
		settings.add_child(view_row)
		light_button = add_action(view_row, "Light", "", _cycle_light)
		light_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_data_button = add_action(view_row, "Readout", "", toggle_data)
		_data_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graphics_button = add_action(settings, "Resolution", "", _toggle_graphics)
	board_button = add_action(settings, "Board", "", _cycle_board)
	add_action(settings, "Back", "Volver", func(): show_settings(false), true)
	var prefs := ConfigFile.new()
	if prefs.load(preference_file) == OK:
		var saved_zoom: Variant = prefs.get_value("surf", "camera_distance_step", ZOOM_DEFAULT)
		if saved_zoom is int: zoom_index = clampi(saved_zoom, 0, ZOOM_LAST)
		muted = prefs.get_value("surf", "muted", false) == true
		cap = 30 if prefs.get_value("surf", "fps_cap", 60) == 30 else 60
		if prefs.has_section_key("surf", "low_resolution") or prefs.has_section_key("surf", "auto_resolution"):
			modest = prefs.get_value("surf", "low_resolution", false) == true
			auto_resolution = prefs.get_value("surf", "auto_resolution", false) == true
		show_data = prefs.get_value("surf", "ride_data", false) == true
		var saved_light: Variant = prefs.get_value("surf", "light", 0)
		if saved_light is int: light_index = clampi(saved_light, 0, LIGHTS.size() - 1)
		var saved_board := StringName(str(prefs.get_value("surf", "board", board)))
		if BOARD_NAMES.has(saved_board): board = saved_board
	apply_settings()
	shade.hide()
	show_settings(false)
	get_viewport().size_changed.connect(_layout)
	_layout()

func box(tint: Color, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.set_corner_radius_all(radius)
	return style

func add_action(parent: Control, id: String, caption: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.name = id
	b.text = caption
	b.custom_minimum_size.y = 44
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_stylebox_override("normal", box(FOAM if primary else Color("23434a"), 6))
	b.add_theme_stylebox_override("hover", box(PEARL if primary else Color("31545a"), 6))
	b.add_theme_stylebox_override("pressed", box(Color("a7c3b4") if primary else Color("3e6265"), 6))
	for state in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, INK if primary else PEARL)
	var outline := box(Color.TRANSPARENT, 6)
	outline.set_border_width_all(2)
	outline.border_color = Color("d2c68d")
	b.add_theme_stylebox_override("focus", outline)
	b.pressed.connect(action)
	parent.add_child(b)
	buttons.append(b)
	return b

func _layout() -> void:
	_apply_3d_scale()
	var physical_width := float(get_window().size.x)
	var dp := 1.0
	var safe := Vector2.ZERO
	if OS.has_feature("web"):
		# Device-pixel ratios and notch margins in the HTML canvas's real CSS coordinates.
		var document = JavaScriptBridge.get_interface("document")
		var browser_window = JavaScriptBridge.get_interface("window")
		if document != null and browser_window != null:
			var canvas = document.getElementById("canvas")
			if canvas != null:
				physical_width = maxf(1.0, float(canvas.getBoundingClientRect().width))
			var style = browser_window.getComputedStyle(document.documentElement)
			safe = Vector2(str(style.getPropertyValue("--surf-safe-right")).to_float(), str(style.getPropertyValue("--surf-safe-top")).to_float())
	elif OS.has_feature("mobile"):
		dp = clampf(DisplayServer.screen_get_dpi() / 160.0, 1.0, 4.0)
	# Rasterise the HUD at its final size. Scaling `host` instead stretches
	# already-rendered glyphs (about 3x on a phone held upright) and blurs them.
	_fit_ui_scale(physical_width, dp)
	var span := get_viewport().get_visible_rect().size
	var scale_factor := span.x / maxf(physical_width, 1.0) * dp
	# The headless display has no physical window; native / browser coordinate units do.
	if DisplayServer.get_name() == "headless": scale_factor = 1.0
	host.scale = Vector2.ONE * scale_factor
	host.size = span / scale_factor
	if OS.has_feature("mobile") and not OS.has_feature("web"):
		var rect := DisplayServer.get_display_safe_area()
		var screen := DisplayServer.screen_get_size()
		if rect.has_area(): safe = Vector2(maxi(0, screen.x - rect.end.x), maxi(0, rect.position.y)) / dp
	_place_controls(safe)

func _place_controls(safe: Vector2) -> void:
	first_ride.place(host.size.x, safe.y)
	pause_button.size = Vector2(48, 48)
	pause_button.position = Vector2(host.size.x - safe.x - 56, safe.y + 6)
	panel.custom_minimum_size.x = minf(342.0, maxf(180, host.size.x - 28))
	if practice_enabled:
		readout.size = Vector2(192, 36)
		readout.position = Vector2((host.size.x - readout.size.x) * .5, safe.y + 12.)
		_beach_button.size = Vector2(188, 46)
		_beach_button.position = Vector2((host.size.x - _beach_button.size.x) * .5, host.size.y - 78.)
	# Keep every action reachable on short landscape screens.
	var short_window := host.size.y < 356.
	for b in buttons:
		if b != pause_button and b != _beach_button:
			b.custom_minimum_size.y = 36. if short_window else 44.
			b.add_theme_font_size_override("font_size", 14 if short_window else 16)
	heading.add_theme_font_size_override("font_size", 22 if short_window else 27)

func offer_wave(value: bool) -> void:
	if not practice_enabled or _beach_ready == value: return
	_beach_ready = value
	_beach_button.visible = value and not shade.visible

func show_waves() -> void:
	if not practice_enabled: return
	set_paused(true)
	home.hide()
	settings.hide()
	if _guide_page: _guide_page.hide()
	heading.text = "Coger una ola"
	wave_picker.open()

func _start_wave(kind: StringName, side: int) -> void:
	set_paused(false)
	wave_requested.emit(kind, side)

func show_repeat() -> void:
	if _repeat: _repeat.show()

func _repeat_wave() -> void:
	set_paused(false)
	repeat_requested.emit()

func toggle_data() -> void:
	if not practice_enabled: return
	show_data = not show_data
	readout.reset()
	update_preferences()

func _cycle_light() -> void:
	light_index = (light_index + 1) % LIGHTS.size()
	update_preferences()
	light_changed.emit(light_index)

func show_settings(value: bool) -> void:
	if _guide_page: _guide_page.hide()
	if wave_picker: wave_picker.hide()
	home.visible = not value
	settings.visible = value
	heading.text = "Ajustes" if value else "Mar de Fondo"
	if shade.visible:
		var first: Button = mute_button if value else home.get_child(0)
		first.grab_focus()

func set_paused(value: bool) -> void:
	if shade.visible == value: return
	shade.visible = value
	pause_button.visible = not value
	if _beach_button: _beach_button.visible = _beach_ready and not value
	if readout: readout.visible = false
	first_ride.suspend(value)
	get_tree().paused = value
	show_settings(false)
	paused_toggled.emit(value)

func _replay_hints() -> void:
	first_ride.reset()
	set_paused(false)

func _restart() -> void:
	set_paused(false)
	restart_requested.emit()

func _step_zoom(direction: int) -> void:
	var next := clampi(zoom_index + direction, 0, ZOOM_LAST)
	if next == zoom_index: return
	zoom_index = next
	update_preferences()
	zoom_changed.emit(zoom_factor)

func _toggle_audio() -> void:
	muted = not muted
	update_preferences()
	muted_toggled.emit(muted)

func _toggle_cap() -> void:
	cap = 30 if cap == 60 else 60
	update_preferences()

## Cycles full -> reduced -> automatic -> full.
func _toggle_graphics() -> void:
	if auto_resolution:
		auto_resolution = false
		modest = false
	elif modest:
		auto_resolution = true
		modest = false
	else:
		modest = true
	update_preferences()


func _cycle_board() -> void:
	var kinds := BOARD_NAMES.keys()
	set_board(kinds[(kinds.find(board) + 1) % kinds.size()])
	update_preferences()


func set_board(kind: StringName) -> void:
	if not BOARD_NAMES.has(kind): return
	board = kind
	if board_button != null: board_button.text = "Tabla: %s" % BOARD_NAMES[board]
	board_selected.emit(board)


## Window content-scale factor that makes one canvas unit equal `unit_px` device
## pixels under canvas_items stretch with the expand aspect. Returns 0 if undefined.
static func ui_scale_factor(window_px: Vector2, base: Vector2, unit_px: float) -> float:
	if base.x <= 0.0 or base.y <= 0.0 or window_px.x <= 0.0 or window_px.y <= 0.0 or unit_px <= 0.0:
		return 0.0
	var stretch := minf(window_px.x / base.x, window_px.y / base.y)
	return clampf(unit_px / stretch, 0.25, 8.0)


func _fit_ui_scale(physical_width: float, dp: float) -> void:
	var window := get_window()
	# Headless has no real window; the pixel-art prototype owns its own viewport scaling.
	if DisplayServer.get_name() == "headless" or window.content_scale_mode != Window.CONTENT_SCALE_MODE_CANVAS_ITEMS:
		return
	var unit_px := float(window.size.x) / maxf(physical_width, 1.0) * dp
	var wanted := ui_scale_factor(Vector2(window.size), Vector2(window.content_scale_size), unit_px)
	if wanted > 0.0 and not is_equal_approx(window.content_scale_factor, wanted):
		window.content_scale_factor = wanted


## Cap only the 3D raster. The area ceiling keeps panoramic windows from
## becoming more expensive than a 1152 × 480 target; the HUD stays native.
static func compact_3d_scale(output_size: Vector2, requested_scale: float) -> float:
	var short_edge := minf(output_size.x, output_size.y)
	if short_edge <= 0.0:
		return requested_scale
	var area_scale := sqrt((1152.0 * 480.0) / (output_size.x * output_size.y))
	return minf(requested_scale, minf(480.0 / short_edge, area_scale))


func _apply_3d_scale() -> void:
	var scale_3d := adaptive.scale if auto_resolution else (0.72 if modest else 1.0)
	var window := get_window()
	if (modest or auto_resolution) and compact_profile:
		# Integer/pixel-art layout should retain its chosen resolution.
		if window.content_scale_mode != Window.CONTENT_SCALE_MODE_VIEWPORT:
			# Auto adapts the already-capped 3D raster, not the UI/output.
			# Applying only a min() here pins all steps on a high-DPI canvas.
			scale_3d = compact_3d_scale(Vector2(window.size), 0.85) * scale_3d if auto_resolution \
				else compact_3d_scale(Vector2(window.size), scale_3d)
	get_viewport().scaling_3d_scale = scale_3d


func _process(delta: float) -> void:
	if not auto_resolution or get_tree().paused: return
	if adaptive.observe(delta):
		_apply_3d_scale()

func update_preferences() -> void:
	apply_settings()
	var prefs := ConfigFile.new()
	prefs.load(preference_file)
	prefs.set_value("surf", "camera_distance_step", zoom_index)
	prefs.set_value("surf", "muted", muted)
	prefs.set_value("surf", "fps_cap", cap)
	prefs.set_value("surf", "low_resolution", modest)
	prefs.set_value("surf", "auto_resolution", auto_resolution)
	prefs.set_value("surf", "board", String(board))
	if practice_enabled:
		prefs.set_value("surf", "light", light_index)
		prefs.set_value("surf", "ride_data", show_data)
	prefs.save(preference_file)

func apply_settings() -> void:
	closer_button.disabled = zoom_index <= 0
	farther_button.disabled = zoom_index >= ZOOM_LAST
	zoom_label.text = "Cámara\n%s×" % ("%.2f" % zoom_factor).replace(".", ",")
	AudioServer.set_bus_mute(0, muted)
	Engine.max_fps = cap
	adaptive.compact = compact_profile
	adaptive.set_frame_cap(cap)
	if auto_resolution and not _adaptive_active:
		adaptive.reset()
	_apply_3d_scale()
	_adaptive_active = auto_resolution
	board_button.text = "Tabla: %s" % BOARD_NAMES[board]
	mute_button.text = "Sonido: %s" % ("desactivado" if muted else "activado")
	fps_button.text = "Límite: %d FPS" % cap
	if light_button:
		light_button.text = "Luz · " + LIGHTS[light_index]
		_data_button.text = "Datos · Sí" if show_data else "Datos · No"
		mute_button.text = "Sin sonido" if muted else "Con sonido"
		fps_button.text = "%d FPS" % cap
	var detail := "automática" if auto_resolution else ("reducida" if modest else "completa")
	graphics_button.text = "Resolución 3D: %s" % detail

func button_at(point: Vector2) -> Button:
	for b in buttons:
		if not b.is_visible_in_tree() or b.disabled: continue
		var local := b.get_global_transform_with_canvas().affine_inverse() * point
		if Rect2(Vector2.ZERO, b.size).has_point(local): return b
	return null

func _input(e: InputEvent) -> void:
	if practice_enabled and e is InputEventJoypadButton and e.button_index == JOY_BUTTON_START and e.pressed:
		get_viewport().set_input_as_handled()
		set_paused(not shade.visible)
		return
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if shade.visible and not home.visible: show_settings(false)
		else: set_paused(not shade.visible)
		return
	# Native touch, not a synthesized mouse event: only a complete tap activates.
	if e is InputEventScreenTouch:
		var target := button_at(e.position)
		if e.pressed and touch_id < 0 and is_instance_valid(target):
			touch_id = e.index
			touch_owner = target
			get_viewport().set_input_as_handled()
		elif not e.pressed and e.index == touch_id:
			var owner_button := touch_owner
			touch_id = -1
			touch_owner = null
			get_viewport().set_input_as_handled()
			if not e.canceled and owner_button == target and is_instance_valid(target): target.pressed.emit()
		elif shade.visible: get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag and (e.index == touch_id or shade.visible):
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		touch_id = -1
		touch_owner = null
