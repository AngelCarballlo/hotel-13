extends CanvasLayer
## UI owns only touches which began on the HUD. The controller reads _unhandled_input.

signal paused_toggled(value: bool)
signal restart_requested
signal muted_toggled(value: bool)

const PREFS := "user://surf_settings.cfg"
const PEARL := Color("ebf2e7")
const FOAM := Color("bad3c5")
const INK := Color("123239")
const SEA_LOCK_REASON := "Cambia el oleaje desde la arena seca."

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
var _panel_style: StyleBoxFlat
var mute_button: Button
var graphics_button: Button
var fps_button: Button
var sea_button: Button
var sea_hint := Label.new()
var read_sea: Callable
var can_change_sea: Callable
var request_sea: Callable
var touch_owner: Button
var touch_id := -1
var muted := false
var modest := false
var cap := 60
var buttons: Array[Button] = []
var preference_file := PREFS

func _init(path: String = PREFS) -> void:
	preference_file = path

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(host)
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
	_panel_style = box(Color(0.055, 0.143, 0.155, 0.95), 14)
	_panel_style.set_border_width_all(1)
	_panel_style.border_color = Color(0.72, 0.85, 0.80, 0.24)
	_panel_style.content_margin_left = 20
	_panel_style.content_margin_right = 20
	panel.add_theme_stylebox_override("panel", _panel_style)
	center.add_child(panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 4)
	panel.add_child(stack)
	_eyebrow.text = "GHERKIN GAMES     /     SESIÓN LIBRE"
	_eyebrow.add_theme_color_override("font_color", FOAM)
	_eyebrow.add_theme_font_size_override("font_size", 10)
	stack.add_child(_eyebrow)
	heading.add_theme_color_override("font_color", PEARL)
	stack.add_child(heading)
	stack.add_child(home)
	stack.add_child(settings)
	add_action(home, "Resume", "Continuar", func(): set_paused(false), true)
	add_action(home, "Settings", "Ajustes", func(): show_settings(true))
	add_action(home, "Restart", "Volver a la playa", _restart)
	mute_button = add_action(settings, "Mute", "", _toggle_audio)
	fps_button = add_action(settings, "Cap", "", _toggle_cap)
	graphics_button = add_action(settings, "Resolution", "", _toggle_graphics)
	sea_button = add_action(settings, "SeaConditions", "", _toggle_sea)
	sea_button.add_theme_stylebox_override("disabled", box(Color("1d363b"), 6))
	sea_button.add_theme_color_override("font_disabled_color", FOAM)
	sea_hint.name = "DrySandNotice"
	sea_hint.text = SEA_LOCK_REASON
	sea_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sea_hint.add_theme_color_override("font_color", FOAM)
	sea_hint.add_theme_font_size_override("font_size", 12)
	sea_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	settings.add_child(sea_hint)
	add_action(settings, "Back", "Volver", func(): show_settings(false), true)
	var prefs := ConfigFile.new()
	if prefs.load(preference_file) == OK:
		muted = prefs.get_value("surf", "muted", false) == true
		cap = 30 if prefs.get_value("surf", "fps_cap", 60) == 30 else 60
		modest = prefs.get_value("surf", "low_resolution", false) == true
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
	var span := get_viewport().get_visible_rect().size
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
	var scale_factor := span.x / maxf(physical_width, 1.0) * dp
	# The headless display has no physical window; native / browser coordinate units do.
	if DisplayServer.get_name() == "headless": scale_factor = 1.0
	host.scale = Vector2.ONE * scale_factor
	host.size = span / scale_factor
	if OS.has_feature("mobile") and not OS.has_feature("web"):
		var rect := DisplayServer.get_display_safe_area()
		var screen := DisplayServer.screen_get_size()
		if rect.has_area(): safe = Vector2(maxi(0, screen.x - rect.end.x), maxi(0, rect.position.y)) / dp
	pause_button.size = Vector2(48, 48)
	pause_button.position = Vector2(host.size.x - safe.x - 56, safe.y + 6)
	panel.custom_minimum_size.x = minf(305.0, maxf(180, host.size.x - 28))
	# Short landscape: save decoration and gaps rather than reducing the 44px touch targets.
	var compact := host.size.y < 360.0
	_eyebrow.visible = not compact
	heading.add_theme_font_size_override("font_size", 23 if compact else 27)
	settings.add_theme_constant_override("separation", 2 if compact else 4)
	_panel_style.content_margin_top = 8 if compact else 15
	_panel_style.content_margin_bottom = _panel_style.content_margin_top

func set_sea_controls(current: Callable, available: Callable, apply: Callable) -> void:
	read_sea = current
	can_change_sea = available
	request_sea = apply
	_refresh_sea()

func _toggle_sea() -> void:
	request_sea.call(_other_sea(read_sea.call()))
	_refresh_sea()

func _refresh_sea() -> void:
	if not is_instance_valid(sea_button): return
	var connected := read_sea.is_valid() and can_change_sea.is_valid() and request_sea.is_valid()
	sea_button.visible = connected
	sea_hint.hide()
	if not connected: return
	var current: StringName = read_sea.call()
	sea_button.text = "Oleaje: %s" % _sea_label(current)
	sea_button.disabled = not bool(can_change_sea.call())
	sea_hint.visible = sea_button.disabled
	sea_button.accessibility_description = SEA_LOCK_REASON if sea_button.disabled else "Cambia a %s." % _sea_label(_other_sea(current))

static func _sea_label(preset: StringName) -> String:
	return "Mar suave" if preset == &"calm" else "Serie viva"

static func _other_sea(preset: StringName) -> StringName:
	return &"live" if preset == &"calm" else &"calm"

func show_settings(value: bool) -> void:
	_refresh_sea()
	home.visible = not value
	settings.visible = value
	heading.text = "Ajustes" if value else "Mar de Fondo"
	if shade.visible:
		var first: Button = (settings if value else home).get_child(0)
		first.grab_focus()

func set_paused(value: bool) -> void:
	if shade.visible == value: return
	shade.visible = value
	pause_button.visible = not value
	get_tree().paused = value
	show_settings(false)
	paused_toggled.emit(value)

func _restart() -> void:
	set_paused(false)
	restart_requested.emit()

func _toggle_audio() -> void:
	muted = not muted
	update_preferences()
	muted_toggled.emit(muted)

func _toggle_cap() -> void:
	cap = 30 if cap == 60 else 60
	update_preferences()

func _toggle_graphics() -> void:
	modest = not modest
	update_preferences()

func update_preferences() -> void:
	apply_settings()
	var prefs := ConfigFile.new()
	prefs.set_value("surf", "muted", muted)
	prefs.set_value("surf", "fps_cap", cap)
	prefs.set_value("surf", "low_resolution", modest)
	prefs.save(preference_file)

func apply_settings() -> void:
	AudioServer.set_bus_mute(0, muted)
	Engine.max_fps = cap
	get_viewport().scaling_3d_scale = 0.72 if modest else 1.0
	mute_button.text = "Sonido: %s" % ("desactivado" if muted else "activado")
	fps_button.text = "Límite: %d FPS" % cap
	graphics_button.text = "Resolución 3D: %s" % ("reducida" if modest else "completa")

func button_at(point: Vector2) -> Button:
	for b in buttons:
		if not b.is_visible_in_tree() or b.disabled: continue
		var local := b.get_global_transform_with_canvas().affine_inverse() * point
		if Rect2(Vector2.ZERO, b.size).has_point(local): return b
	return null

func _input(e: InputEvent) -> void:
	if e.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if shade.visible and settings.visible: show_settings(false)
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
