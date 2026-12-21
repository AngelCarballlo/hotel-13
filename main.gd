extends Node3D
## Single owner for the epoch, stage lifecycle, and update order.

const FIELD := preload("res://ocean/wave_field.gd")
const OCEAN := preload("res://water/ocean_surface.gd")
const BREAKER := preload("res://ocean/breaker.gd")
const COAST := preload("res://coast/coast.gd")
const RIDER := preload("res://rider/surf_controller.gd")
const SURFER := preload("res://presentation/surfer_visual.gd")
const CAMERA := preload("res://presentation/chase_camera.gd")
const AUDIO := preload("res://coast/surf_audio.gd")
const PAUSE := preload("res://ui/pause_menu.gd")

const BEACH_START := Vector3(0.0, 0.42, 6.0)
const DRY_SWITCH_Z := 2.0
const DEFAULT_SEA: StringName = &"live"
const SEA_SEVERITY := {&"calm": 0.22, &"live": 0.55}

var sim_time := 0.0
var ocean
var breaker
var coast
var rider
var surfer
var chase
var sound
var pause_menu
var _sea_conditions: StringName = DEFAULT_SEA
var sea_conditions: StringName:
	get: return _sea_conditions

func _ready() -> void:
	FIELD.configure(float(SEA_SEVERITY[DEFAULT_SEA]), 0)
	ocean = OCEAN.new()
	breaker = BREAKER.new()
	coast = COAST.new()
	rider = RIDER.new()
	surfer = SURFER.new()
	chase = CAMERA.new()
	sound = AUDIO.new()
	pause_menu = PAUSE.new()
	ocean.set_field(FIELD)
	rider.set_wave_field(FIELD)
	rider.set_ground_height(coast.sample_ground)
	rider.position = BEACH_START
	for node in [coast, ocean, breaker, rider, chase, sound, pause_menu]:
		add_child(node)
	rider.add_child(surfer)
	chase.current = true
	chase.reset_chase(rider.global_position, Vector3.FORWARD, &"walk")
	breaker.set_water_material(ocean.water_material())
	rider.landed.connect(func(impact: float, _clean: bool) -> void:
		ocean.notify_impact(rider.global_position, impact)
	)
	chase.set_surface_height(func(xz: Vector2) -> float:
		return maxf(coast.sample_ground(xz.x, xz.y), FIELD.sample_height(xz.x, xz.y, sim_time))
	)
	chase.set_shell_probe(func(p: Vector3, radius: float, lead: float) -> bool:
		return FIELD.shell_contact(p, sim_time + lead, radius)
	)
	pause_menu.set_sea_controls(
		func() -> StringName: return sea_conditions, can_change_sea_conditions, set_sea_conditions
	)
	pause_menu.restart_requested.connect(_restart)
	pause_menu.muted_toggled.connect(sound.set_muted)
	pause_menu.paused_toggled.connect(func(value: bool) -> void: rider.set_controls_enabled(not value))
	_apply_world(0.0)

## Apply only behind the tideline. Moving a shell around a paused surfer can trap
## them behind the lip at resume, even if the board has not been moved.
func can_change_sea_conditions() -> bool:
	return is_node_ready() and is_inside_tree() and get_tree().paused \
		and rider.state == &"walk" and rider.global_position.z >= DRY_SWITCH_Z

## UI contract: false is a no-op (unknown, still playing, or not on dry sand).
## The controller, clock and camera are untouched; only the water is rebuilt.
func set_sea_conditions(preset: StringName) -> bool:
	if not SEA_SEVERITY.has(preset) or not can_change_sea_conditions():
		return false
	if preset == _sea_conditions:
		return true
	FIELD.configure(float(SEA_SEVERITY[preset]), 0)
	_sea_conditions = preset
	var p: Vector3 = rider.global_position
	ocean.set_rider(p, 0.0, false)
	ocean.reanchor_waves(sim_time)
	breaker.set_focus_x(p.x)
	breaker.apply_time(sim_time)
	return true

func _physics_process(delta: float) -> void:
	sim_time += delta
	rider.set_camera_heading(-chase.global_transform.basis.z)
	rider.advance(delta, sim_time)
	_apply_world(delta)

func _apply_world(delta: float) -> void:
	var p: Vector3 = rider.global_position
	var heading: Vector3 = -rider.global_transform.basis.z
	heading.y = 0.0
	if heading.length_squared() < 0.01:
		heading = Vector3.FORWARD
	else:
		heading = heading.normalized()
	var v: Vector3 = rider.velocity
	var state: StringName = rider.state
	ocean.set_rider(p, v.length(), state == &"surf")
	ocean.apply_time(sim_time)
	breaker.set_focus_x(p.x)
	breaker.apply_time(sim_time)
	surfer.set_context(rider.paddling, rider.landing_compression, rider.wipeout_progress)
	surfer.apply_pose(delta, state, v, rider.charge, rider.surface_normal, rider.lean)
	chase.set_wave_context(rider.tube_amount, rider.surface_normal)
	chase.set_rider_anchor(surfer.camera_anchor_world())
	chase.advance(delta, p, v, state, heading)
	coast.track_rider(p, v, state)
	sound.set_motion_context(p, rider.lean, rider.charge)
	sound.advance(delta, state, v.length(), rider.tube_amount)
	if coast.has_method("apply_time"):
		coast.apply_time(sim_time)

func _input(event: InputEvent) -> void:
	var mouse: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	var touch: bool = event is InputEventScreenTouch and event.pressed
	if mouse or touch:
		sound.start()

func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
