extends Node3D
## One fixed water clock for the field, shell, board, camera, mesh and foam.

const FIELD := preload("res://water/v2/navigable_field.gd")
const BED := preload("res://water/v2/coast_bed.gd")
const OCEAN := preload("res://water/v2/surface_mesh.gd")
const BREAKER := preload("res://water/v2/breaker.gd")
const WATER_MATERIALS := preload("res://water/v2/materials.gd")
const SPRAY := preload("res://water/v2/spray.gd")
const COAST := preload("res://coast/coast.gd")
const RIDER := preload("res://rider/surf_controller.gd")
const SURFER := preload("res://presentation/surfer_visual.gd")
const CAMERA := preload("res://presentation/chase_camera.gd")
const AUDIO := preload("res://coast/surf_audio.gd")
const PAUSE := preload("res://ui/pause_menu.gd")
const PERF := preload("res://ui/perf_overlay.gd")
const STATS := preload("res://ui/session_stats.gd")
const ARCADE_RUN := preload("res://ui/arcade_run.gd")
const RECORDS := "user://surf_records.cfg"

const BEACH_START := Vector3(0.0,0.42,6.0)

## Exported so native replay tests can explicitly instantiate the shore route.
@export var arcade_mode := true
var _mode_selected := false
var sim_time := 0.0
var ocean: OCEAN
var breaker: BREAKER
var coast: COAST
var rider: RIDER
var surfer: SURFER
var chase: CAMERA
var sound: AUDIO
var pause_menu: PAUSE
var spray: SPRAY
var impact_foam := preload("res://water/v2/impact_foam.gd").new()
var water_v2 := FIELD.new()
var stats := STATS.new()
var arcade_run: ARCADE_RUN
var _water_materials: Array[ShaderMaterial] = []
var _continuity := 0
var _compact_clock := false
var _water_draw_pending := false
var _world_ready := false
var _perf: PERF


func get_water_v2() -> RefCounted:
	return water_v2


func _ready() -> void:
	var compact := OS.has_feature("web") or OS.has_feature("mobile") or "--compact" in OS.get_cmdline_user_args()
	_compact_clock = compact
	var linea := not "--classic-art" in OS.get_cmdline_user_args()
	var perftest := "--perf" in OS.get_cmdline_user_args()
	if not _mode_selected and "--free-surf" in OS.get_cmdline_user_args():
		arcade_mode = false
	if OS.has_feature("web"):
		var loc=JavaScriptBridge.get_interface("location")
		var options := PackedStringArray() if loc == null else String(loc.search).trim_prefix("?").split("&")
		linea = not options.has("art=classic")
		perftest = options.has("perf=1")
		if not _mode_selected and options.has("mode=free"):
			arcade_mode = false
	# Optional art prototype for native builds.
	var pixel_art: bool = false if OS.has_feature("web") else "--pixel-art" in OS.get_cmdline_user_args()
	if pixel_art:
		var window := get_tree().root
		window.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		window.content_scale_size = Vector2i(640,360)
		window.content_scale_factor = 1.0
		window.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_INTEGER
		window.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	if compact:
		Engine.physics_ticks_per_second = 30
		# One step per draw makes a 20 FPS device run the whole game at 2/3 speed.
		# Two restores real-time play down to 15 FPS without unbounded catch-up.
		Engine.max_physics_steps_per_frame = 2
	if not water_v2.reset(compact) or (compact and not water_v2.coastal.start_swell()):
		push_error("Coastal water failed to initialize")
		set_physics_process(false)
		return
	sim_time = water_v2.time()
	ocean = OCEAN.new()
	breaker = BREAKER.new()
	coast = COAST.new()
	coast.linea = linea
	rider = RIDER.new()
	surfer = SURFER.new()
	chase = CAMERA.new()
	sound = AUDIO.new()
	sound.set_arcade_mode(arcade_mode)
	pause_menu = PAUSE.new()
	spray = SPRAY.new()
	spray.pixel_art = pixel_art
	spray.linea = linea
	for kind in [&"surface",&"shore",&"lip"]:
		_water_materials.append(WATER_MATERIALS.create(kind, linea))
	for mat in _water_materials:
		mat.set_shader_parameter("impact_foam",impact_foam.texture)
		mat.set_shader_parameter("pixel_art",pixel_art)
	coast.set_bed_sampler(BED.height)
	water_v2.coastal.plunge = preload("res://water/v2/plunging_wave.gd").new()
	water_v2.coastal.plunge.origin = sim_time - (4.8 if arcade_mode else 0.0)
	breaker.plunge = water_v2.coastal.plunge
	ocean.configure(water_v2.coastal,_water_materials[0],_water_materials[1])
	# The curling bank has support (-30,14); outside it the same navigable
	# ocean stays present, but every section of the thin sheet is buried.
	# Keep >4.7 m on either side for the end fade and identical grid points.
	breaker.configure(water_v2.coastal.face_at,water_v2.coastal.break_hint,-36.0,21.0,1.0 if compact else 0.75)
	_water_materials[2].set_shader_parameter("sheet_contact",true)
	breaker.set_water_material(_water_materials[2])
	breaker.set_surface_sampler(water_v2.coastal.surface_at, water_v2.coastal.surface_contact)
	breaker.set_bed_sampler(BED.height)
	breaker.set_contact_medium(water_v2.coastal.REENTRY_DENSITY,0.012)
	breaker.reentry.connect(water_v2.coastal.queue_reentry)
	breaker.set_bulk_samplers(water_v2.sample_velocity,water_v2.sample_normal)
	water_v2.breaker = breaker
	rider.arcade_mode = arcade_mode
	rider.set_wave_field(water_v2)
	rider.enable_physical_water(water_v2.fluid_segments)
	rider.set_ground_height(coast.sample_ground)
	rider.position = BEACH_START
	for node in [coast,ocean,breaker,spray,rider,chase,sound,pause_menu]:
		add_child(node)
	breaker.breaking_sample.connect(spray.emit_break)
	breaker.reentry.connect(spray.emit_reentry)
	breaker.reentry.connect(impact_foam.deposit)
	breaker.reentry.connect(sound.break_reentry)
	rider.water_entry.connect(sound.board_entry)
	rider.water_entry.connect(func(point:Vector3,incident:Vector3,impulse:float,flight:float) -> void:
		# Deposit the normal impulse once, without adding water mass.
		water_v2.coastal.queue_reentry(point,incident,0.62,impulse,flight)
		spray.emit_reentry(point,incident,0.62,impulse,flight)
	)
	spray.configure_water(func(x:float,z:float) -> float:
		var s := water_v2.coastal.face_at(x,z)
		return s.x if s.z > 0.008 else NAN,
		func(x:float,z:float) -> Vector3: return water_v2.sample_velocity(x,z,sim_time))
	rider.state_changed.connect(func(before:StringName,after:StringName) -> void:
		if before == &"wipeout" or after == &"walk":
			_continuity += 1
	)
	rider.add_child(surfer)
	surfer.set_arcade_pose(arcade_mode)
	chase.set_arcade_framing(arcade_mode)
	chase.current = true
	chase.reset_chase(rider.global_position,Vector3.FORWARD,&"walk")
	chase.set_tube_roof(breaker.roof_at)
	chase.set_surface_height(func(xz:Vector2) -> float:
		return maxf(coast.sample_ground(xz.x,xz.y),water_v2.sample_height(xz.x,xz.y,sim_time))
	)
	chase.set_shell_probe(func(p:Vector3,radius:float,lead:float) -> bool:
		return water_v2.shell_contact(p,sim_time+lead,radius)
	)
	stats.load_from(RECORDS)
	pause_menu.set_stats_text(stats.summary())
	chase.set_zoom_factor(pause_menu.zoom_factor)
	pause_menu.zoom_changed.connect(chase.set_zoom_factor)
	rider.set_board_profile(pause_menu.board)
	pause_menu.board_selected.connect(rider.set_board_profile)
	if not arcade_mode:
		rider.state_changed.connect(_track_ride)
	if arcade_mode:
		arcade_run = ARCADE_RUN.new()
		pause_menu.mount_arcade(arcade_run)
		arcade_run.wave_at = func(pos: Vector3) -> int:
			return int(water_v2.coastal.plunge.local_crest(pos.x, pos.z, sim_time).z)
		arcade_run.guide_target = _next_wave_target
		arcade_run.view_forward = func() -> Vector3: return -chase.global_transform.basis.z
		arcade_run.retry_requested.connect(_restart)
		arcade_run.rewarded.connect(sound.play_reward)
		# Begin on the open first face; no opening countdown, paddle or cut.
		var x := -17.0
		var z: float = water_v2.coastal.plunge.local_crest(x,-42.0,sim_time).x+3.6
		rider.place_on_board(Vector3(x,0.0,z),Vector3(0.94,0.0,0.34),7.2,sim_time)
		chase.reset_chase(rider.global_position,rider.heading,rider.state)
	pause_menu.restart_requested.connect(_restart)
	pause_menu.mode_requested.connect(restart_in_mode)
	pause_menu.muted_toggled.connect(sound.set_muted)
	pause_menu.paused_toggled.connect(func(value:bool) -> void:
		rider.set_controls_enabled(not value and (arcade_run == null or not arcade_run.finished))
	)
	_apply_world(0.0)
	_world_ready = true
	if perftest:
		_perf = PERF.new()
		_perf.name = "PerfOverlay"
		add_child(_perf)
		water_v2.profile_cpu = _perf.record_water


func _physics_process(delta:float) -> void:
	if not _world_ready:
		return
	var started := _perf_time()
	if not step_simulation(delta,_compact_clock):
		push_error("Coastal solver refused an unsafe step; freezing at the last committed epoch")
	_perf_record(PERF.Stage.PHYSICS,started)


## Advance a frame using only the water ticks that committed. The frame
## driver reports a rejection; headless replays can also inspect it directly.
func step_simulation(delta:float, hold_water_uploads := false) -> bool:
	breaker.defer_draw = hold_water_uploads
	var previous := sim_time
	var accepted := water_v2.advance(delta)
	sim_time = water_v2.time()
	var elapsed := sim_time-previous
	if elapsed > 0.0:
		var started := _perf_time()
		rider.set_camera_heading(-chase.global_transform.basis.z)
		rider.advance(elapsed,sim_time)
		if arcade_run != null and not arcade_run.finished:
			arcade_run.advance(elapsed,rider)
			if arcade_run.finished: rider.set_controls_enabled(false)
		_perf_record(PERF.Stage.RIDER,started)
		_apply_world(elapsed,hold_water_uploads)
	if not accepted:
		set_physics_process(false)
	return accepted


# Each compact display frame can consume two physics ticks. Collision, board,
# input and camera still see both. Upload only the last committed ocean/sheet.
func _process(_delta: float) -> void:
	if _water_draw_pending:
		_water_draw_pending = false
		var started := _perf_time()
		breaker.present_mesh()
		_perf_record(PERF.Stage.SHEET_DRAW,started)
		var p:Vector3 = rider.global_position
		_sync_ocean(p)


func _sync_ocean(p: Vector3) -> void:
	var started := _perf_time()
	ocean.sync(water_v2.epoch(),Vector2(p.x,p.z))
	_perf_record(PERF.Stage.OCEAN_SYNC,started)


func _perf_time() -> int:
	return Time.get_ticks_usec() if _perf != null else 0


func _perf_record(stage: int, started: int) -> void:
	if _perf != null:
		_perf.record(stage,Time.get_ticks_usec()-started)


func _apply_world(delta:float, hold_water_uploads := false) -> void:
	var p: Vector3 = rider.global_position
	var heading: Vector3 = -rider.global_transform.basis.z
	heading.y = 0.0
	heading = Vector3.FORWARD if heading.length_squared() < 0.01 else heading.normalized()
	var v: Vector3 = rider.velocity
	var state: StringName = rider.state
	stats.advance(delta,p,v.length())
	if delta > 0.0 and not arcade_mode:
		pause_menu.first_ride.observe(delta,state,rider.jump_armed)
	if hold_water_uploads:
		_water_draw_pending = true
	else:
		_sync_ocean(p)
	var effects_started := _perf_time()
	for mat in _water_materials:
		mat.set_shader_parameter("ocean_time",sim_time)
	impact_foam.step(delta,water_v2.coastal)
	spray.step(delta,p,v,rider.physical_planing if state==&"surf" else 0.0,_continuity)
	surfer.set_context(rider.paddling,rider.landing_compression,rider.wipeout_progress,
		rider.deck_submergence,rider.physical_planing,rider.slow_surf_time)
	# Duck under an incoming lip before its leading edge reaches the head.
	var tuck:float = rider.charge
	if state == &"surf" and breaker.shell_contact(p+Vector3.UP*1.18,sim_time+0.24,0.42):
		tuck = maxf(tuck,0.86)
	surfer.apply_pose(delta,state,v,tuck,rider.surface_normal,rider.lean)
	var camera_started := _perf_time()
	chase.set_wave_context(rider.tube_amount,rider.surface_normal)
	chase.set_rider_anchor(surfer.camera_anchor_world())
	chase.advance(delta,p,v,state,heading)
	var camera_cost := _perf_time()-camera_started
	if _perf != null:
		_perf.record(PERF.Stage.CAMERA,camera_cost)
	coast.track_rider(p,v,state)
	sound.set_motion_context(p,rider.lean,rider.charge)
	sound.advance(delta,state,v.length(),rider.tube_amount)
	coast.apply_time(sim_time)
	if _perf != null:
		_perf.record(PERF.Stage.EFFECTS,Time.get_ticks_usec()-effects_started-camera_cost)


func _input(event:InputEvent) -> void:
	var mouse: bool = event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT
	var touch: bool = event is InputEventScreenTouch and event.pressed
	if mouse or touch:
		sound.start()


## A ride lasts from the first surf state until the rider falls or walks off;
## a jump (air) is part of the ride.
func _track_ride(before:StringName,after:StringName) -> void:
	var riding_before := before == &"surf" or before == &"air"
	var riding_after := after == &"surf" or after == &"air"
	if riding_after and not riding_before:
		stats.begin_ride()
	elif riding_before and not riding_after:
		if not stats.end_ride().is_empty():
			stats.save(RECORDS)
			pause_menu.set_stats_text(stats.summary())


## The crest to chase when a wave is lost: the nearest one still out to sea,
## aimed a little in front of it where the face stands up.
func _next_wave_target(pos: Vector3) -> Vector3:
	var plunge = water_v2.coastal.plunge
	var x := clampf(pos.x, -30.0, 18.0)
	var here: float = plunge.local_crest(x, pos.z, sim_time).x
	if here > pos.z - 4.0:
		# That crest has passed (or is on top of us): look one wave further out.
		here = minf(plunge.local_crest(x, here - 45.0, sim_time).x, here - 20.0)
	return Vector3(x, 0.0, here + 3.6)


func restart_in_mode(arcade: bool) -> void:
	var scene := load(scene_file_path) as PackedScene
	if scene == null: return
	var next = scene.instantiate()
	next.arcade_mode = arcade
	next._mode_selected = true
	get_tree().paused = false
	get_tree().change_scene_to_node(next)


func _restart() -> void:
	restart_in_mode(arcade_mode)
