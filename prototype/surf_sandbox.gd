extends Node3D
## Free surf. Physics, shoreline, spray and practice starts share one clock.
const LINEUP := preload("res://prototype/lineup.gd")
const GUIDE := """Mantén ↑ o desliza hacia el mar. Gira a los lados. La cresta te lanza y en el aire puedes girar.

Frena con un dedo quieto, Mayús o LT. Salto manual con gesto rápido hacia arriba, Espacio o A. Mira con otro dedo o el stick derecho.

T elige ola. R repite. H muestra datos."""
const FIELD = preload("res://water/v3/wave_field.gd")
const SEA = preload("res://water/analytic/sea_view.gd")
const BED = preload("res://water/v2/coast_bed.gd")
const COAST = preload("res://coast/coast.gd")
const RIDER = preload("res://prototype/analytic_surf_controller.gd")
const VISUAL = preload("res://presentation/surfer_visual.gd")
const CAMERA = preload("res://prototype/reef_chase.gd")
const SOUND = preload("res://coast/surf_audio.gd")
const MENU = preload("res://ui/pause_menu.gd")
var field = FIELD.new()
var coast = COAST.new()
var rider = RIDER.new()
var surfer = VISUAL.new()
var chase = CAMERA.new()
var sea = SEA.new()
var sound = SOUND.new()
var pause_menu = MENU.new()
var sim_time := 0.0
var _feedback := Label.new()
var _notice_time := 0.
var _tube_time := 0.
var _hint_shown := false
var _mood := ColorRect.new()
var _smooth_render := false
var _last_kind := &"tube"
var _last_side := 1
var _tube_mix := 0.
var _saved_hz := 60
var _saved_steps := 8
var _restore_interpolation := false
var _prev_time := 0.0
var _prev_focus := Vector2.ZERO

func _ready() -> void:
	_smooth_render = pause_menu.compact_profile
	set_process(_smooth_render)
	if _smooth_render:
		_restore_interpolation = not get_tree().physics_interpolation
		get_tree().physics_interpolation = true
		_saved_hz = Engine.physics_ticks_per_second
		_saved_steps = Engine.max_physics_steps_per_frame
		Engine.physics_ticks_per_second = 30
		Engine.max_physics_steps_per_frame = 2
	coast.linea = true
	coast.set_bed_sampler(BED.height)
	rider.set_wave_field(field)
	rider.set_ground_height(coast.sample_ground)
	rider.easy_handling = true
	rider.position = Vector3(0, BED.height(0, 20.5), 20.5)
	_add_tube_mood()
	pause_menu.pause_guide = GUIDE
	pause_menu.practice_enabled = true
	sea.compact = _smooth_render
	for node in [coast, sea, rider, chase, sound, pause_menu]: add_child(node)
	_feedback.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback.add_theme_font_size_override("font_size", 16)
	_feedback.add_theme_color_override("font_color", Color("fff3d4"))
	_feedback.add_theme_color_override("font_outline_color", Color("082830cc"))
	_feedback.add_theme_constant_override("outline_size", 5)
	pause_menu.host.add_child(_feedback)
	_feedback.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_feedback.position = Vector2(pause_menu.host.size.x*.5 - 140., 62.)
	_feedback.size = Vector2(280.,28.)
	_feedback.hide()
	rider.add_child(surfer)
	surfer.set_arcade_pose(true)
	chase.future_height = func(p:Vector3,lead:float)->float: return field.sample_height(p.x,p.z,sim_time+lead)
	chase.set_tube_roof(func(x:float,z:float)->float: return field.tube_roof(x,z,sim_time))
	chase.pocket_air = func(p:Vector3)->float: return field.tube_amount(p,sim_time)
	chase.pocket_line = func(x:float,z:float)->Vector3: return field.ride_line(x,z,sim_time)
	chase.set_arcade_framing(true)
	chase.current = true
	chase.reset_chase(rider.position, Vector3.FORWARD, &"walk")
	chase.set_surface_height(func(at:Vector2)->float: return maxf(BED.height(at.x,at.y),field.sample_height(at.x,at.y,sim_time)))
	chase.set_shell_probe(func(p:Vector3,radius:float,lead:float)->bool: return field.shell_contact(p,sim_time+lead,radius))
	rider.water_entry.connect(sound.board_entry)
	rider.water_entry.connect(_splash)
	pause_menu.wave_requested.connect(start_wave)
	pause_menu.repeat_requested.connect(_repeat_wave)
	pause_menu.light_changed.connect(_set_light)
	_set_light(pause_menu.light_index)
	pause_menu.zoom_changed.connect(chase.set_zoom_factor)
	chase.set_zoom_factor(pause_menu.zoom_factor)
	pause_menu.board_selected.connect(rider.set_board_profile)
	pause_menu.board_selected.connect(surfer.set_board_profile)
	surfer.set_board_profile(pause_menu.board)
	rider.set_board_profile(pause_menu.board)
	pause_menu.muted_toggled.connect(sound.set_muted)
	sound.set_muted(pause_menu.muted)
	pause_menu.paused_toggled.connect(func(paused:bool)->void: rider.set_controls_enabled(not paused); _feedback.visible = not paused and _notice_time>0.)
	pause_menu.restart_requested.connect(func()->void:
		get_tree().paused = false
		get_tree().reload_current_scene())
	step_simulation(0.0)
	if _smooth_render:
		reset_physics_interpolation() # Start at the beach, not the origin.

func _exit_tree() -> void:
	if _smooth_render:
		Engine.physics_ticks_per_second = _saved_hz
		Engine.max_physics_steps_per_frame = _saved_steps
	if _restore_interpolation:
		get_tree().physics_interpolation = false

func _set_light(index: int) -> void:
	coast.set_light(index)
	sea.set_light(index)

func _splash(point: Vector3, _incident: Vector3, impulse: float, _flight: float) -> void:
	sea.splash_at(point, sim_time, impulse)

func _repeat_wave() -> void:
	start_wave(_last_kind, _last_side)

func start_wave(kind: StringName, side: int) -> void:
	var start := LINEUP.entry(field, kind, side)
	if start.is_empty(): return
	sound.start()
	pause_menu.readout.reset()
	_feedback.hide()
	_notice_time=0.
	_tube_time=0.
	_hint_shown=true
	pause_menu.show_repeat()
	_last_kind = kind
	_last_side = side
	sim_time = start.time
	rider.start_ride(start.point, start.direction, start.speed, sim_time, start.guide)
	_tube_mix = rider.tube_amount
	sea.reset_trail()
	coast.clear_tracks()
	surfer.reset_pose()
	surfer.set_context(false, 0., 0.)
	surfer.apply_pose(0., rider.state, rider.velocity, 0., rider.surface_normal, 0.)
	chase.set_rider_anchor(surfer.camera_anchor_world())
	chase.reset_chase(rider.position, rider.heading, rider.state)
	step_simulation(0.)
	if _smooth_render: reset_physics_interpolation()

func _process(_delta: float) -> void:
	# Presentation samples the same two ticks as Godot's camera and board.
	# Never advance the rider, contacts, wake stamps or game clock here.
	var fraction := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	var focus := Vector2(rider.position.x, rider.position.z)
	sea.set_visual_frame(lerpf(_prev_time, sim_time, fraction), _prev_focus.lerp(focus, fraction))

func _add_tube_mood()->void:
	var layer := CanvasLayer.new()
	layer.name = "TubeMood"
	layer.layer = 5 # under the pause menu and overlays
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://presentation/tube_mood.gdshader")
	_mood.material = mat
	_mood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mood.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mood.visible = false # no full-screen blend outside the barrel
	layer.add_child(_mood)
	add_child(layer)

func _physics_process(dt:float)->void: step_simulation(dt)

func _notice(title: String, duration: float = 1.05) -> void:
	_feedback.text = title
	_notice_time = duration

func _feedback_step(dt: float, previous: StringName) -> void:
	_notice_time=maxf(0.,_notice_time-dt)
	if not _hint_shown and rider.state==&"walk":
		_hint_shown=true
		_notice("Mantén ↑ hacia el mar", 3.2)
	if rider.under_lip: _tube_time+=dt
	if previous!=rider.state:
		if rider.state==&"wipeout":
			_notice("¡Revolcón!",.8)
			_tube_time=0.
		elif rider.state==&"air":
			_notice("Aéreo  ·  gira a un lado",.88)
		elif rider.state==&"surf":
			if previous==&"air" and rider.last_landing.get("spin",false):
				_notice("360°  ·  impulso")
			elif previous==&"swim" and rider.assisted:
				_notice("En la pared  ·  mantén ↑")
			elif previous==&"wipeout": _notice("De nuevo en la tabla")
	if not rider.under_lip and _tube_time>0.:
		if _tube_time>.75 and rider.state==&"surf":
			_notice(("Tubo  ·  %.1f s" % _tube_time).replace(".",","))
		_tube_time=0.
	_feedback.visible=_notice_time>0.
	if _feedback.visible: _feedback.modulate.a=smoothstep(0.,.24,_notice_time)

func step_simulation(dt:float)->void:
	_prev_time = sim_time
	_prev_focus = Vector2(rider.position.x, rider.position.z)
	sim_time += dt
	var forward:Vector3 = chase.steering_heading()
	forward.y = 0.
	rider.set_camera_heading(forward.normalized())
	var previous: StringName=rider.state
	if dt > 0.: rider.advance(dt, sim_time)
	_feedback_step(dt,previous)
	var p:Vector3 = rider.position
	var v:Vector3 = rider.velocity
	pause_menu.offer_wave(rider.state == &"walk" and p.z >= 16. and v.length_squared() < .05)
	if pause_menu.show_data:
		pause_menu.readout.observe(dt, rider.state, v, rider.under_lip)
	sea.advance(sim_time, p, v, rider.state == &"surf" and rider.physical_wetted_fraction > .01, rider.lean, not _smooth_render or dt == 0.0)
	surfer.set_context(rider.paddling,rider.landing_compression,rider.wipeout_progress,rider.deck_submergence,rider.physical_planing,rider.slow_surf_time)
	surfer.apply_pose(dt,rider.state,v,maxf(maxf(rider.charge,rider.lip_crouch),rider.rail_compression),rider.surface_normal,rider.lean)
	chase.set_wave_context(rider.tube_amount,rider.surface_normal)
	chase.set_rider_anchor(surfer.camera_anchor_world())
	chase.advance(dt,p,v,rider.state,rider.heading)
	coast.track_rider(p,v,rider.state)
	coast.apply_time(sim_time)
	var wanted:float = rider.tube_amount if rider.state == &"surf" else 0.
	var mat := _mood.material as ShaderMaterial
	_tube_mix = lerpf(_tube_mix,clampf(wanted,0.,1.),1.-exp(-3.5*dt))
	_mood.visible = _tube_mix > .01
	if _mood.visible:
		mat.set_shader_parameter("amount",_tube_mix)
		mat.set_shader_parameter("sea_time",sim_time)
	sound.set_motion_context(p,rider.lean,rider.charge)
	sound.advance(dt,rider.state,v.length(),rider.tube_amount)

func _input(e:InputEvent)->void:
	if (e is InputEventScreenTouch or e is InputEventMouseButton or e is InputEventKey or e is InputEventJoypadButton) and e.pressed:
		sound.start()
	if e is InputEventKey and e.pressed and not e.echo and not e.is_command_or_control_pressed() and not e.alt_pressed:
		match e.keycode:
			KEY_T: pause_menu.show_waves()
			KEY_H: pause_menu.toggle_data()
			KEY_R: _repeat_wave()
			_: return
		get_viewport().set_input_as_handled()
