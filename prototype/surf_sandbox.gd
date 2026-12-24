extends Node3D
## Standalone vertical slice, launched via surf_sandbox.tscn; does not spawn the V2 solver.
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
var _mood := ColorRect.new()
var _smooth_render := false
var _restore_interpolation := false
var _prev_time := 0.0
var _prev_focus := Vector2.ZERO

func _ready() -> void:
	_smooth_render = pause_menu.compact_profile
	set_process(_smooth_render)
	if _smooth_render:
		_restore_interpolation = not get_tree().physics_interpolation
		get_tree().physics_interpolation = true
		Engine.physics_ticks_per_second = 30
		Engine.max_physics_steps_per_frame = 2
	coast.linea = true
	coast.set_bed_sampler(BED.height)
	rider.set_wave_field(field)
	rider.set_ground_height(coast.sample_ground)
	rider.easy_handling = true
	rider.position = Vector3(0, BED.height(0, 20.5), 20.5)
	_add_tube_mood()
	pause_menu.pause_guide = "Arrastra para caminar o remar. Gira en diagonal para coger la ola y sube con velocidad para saltar por la cresta. Para mirar alrededor, arrastra con el botón derecho o con un segundo dedo."
	for node in [coast, sea, rider, chase, sound, pause_menu]: add_child(node)
	rider.add_child(surfer)
	surfer.set_arcade_pose(true)
	chase.future_height = func(p:Vector3,lead:float)->float: return field.sample_height(p.x,p.z,sim_time+lead)
	chase.pocket_air = func(p:Vector3)->float: return field.tube_amount(p,sim_time)
	chase.pocket_line = func(x:float,z:float)->Vector3: return field.ride_line(x,z,sim_time)
	chase.set_arcade_framing(true)
	chase.current = true
	chase.reset_chase(rider.position, Vector3.FORWARD, &"walk")
	chase.set_surface_height(func(at:Vector2)->float: return maxf(BED.height(at.x,at.y),field.sample_height(at.x,at.y,sim_time)))
	chase.set_shell_probe(func(p:Vector3,radius:float,lead:float)->bool: return field.shell_contact(p,sim_time+lead,radius))
	rider.water_entry.connect(sound.board_entry)
	pause_menu.zoom_changed.connect(chase.set_zoom_factor)
	chase.set_zoom_factor(pause_menu.zoom_factor)
	pause_menu.board_selected.connect(rider.set_board_profile)
	rider.set_board_profile(pause_menu.board)
	pause_menu.muted_toggled.connect(sound.set_muted)
	pause_menu.paused_toggled.connect(func(paused:bool)->void: rider.set_controls_enabled(not paused))
	pause_menu.restart_requested.connect(func()->void:
		get_tree().paused = false
		get_tree().reload_current_scene())
	step_simulation(0.0)
	if _smooth_render:
		reset_physics_interpolation() # Start at the beach, not the origin.

func _exit_tree() -> void:
	if _restore_interpolation:
		get_tree().physics_interpolation = false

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

func step_simulation(dt:float)->void:
	_prev_time = sim_time
	_prev_focus = Vector2(rider.position.x, rider.position.z)
	sim_time += dt
	var forward:Vector3 = chase.steering_heading()
	forward.y = 0.
	rider.set_camera_heading(forward.normalized())
	if dt > 0.: rider.advance(dt, sim_time)
	var p:Vector3 = rider.position
	var v:Vector3 = rider.velocity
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
	var amount:float = lerpf(float(mat.get_meta("amount",0.)),clampf(wanted,0.,1.),1.-exp(-3.5*dt))
	mat.set_meta("amount",amount)
	mat.set_shader_parameter("amount",amount)
	_mood.visible = amount > .01
	sound.set_motion_context(p,rider.lean,rider.charge)
	sound.advance(dt,rider.state,v.length(),rider.tube_amount)

func _input(e:InputEvent)->void:
	if (e is InputEventScreenTouch or e is InputEventMouseButton or e is InputEventKey) and e.pressed:
		sound.start()
