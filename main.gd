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
const ARCADE_FX := preload("res://presentation/arcade_fx.gd")
const SURFER := preload("res://presentation/surfer_visual.gd")
const CAMERA := preload("res://presentation/chase_camera.gd")
const AUDIO := preload("res://coast/surf_audio.gd")
const PAUSE := preload("res://ui/pause_menu.gd")
const PERF := preload("res://ui/perf_overlay.gd")

# Just beyond the last run-up mesh row; a stationary player stays on dry sand.
const BEACH_START := Vector3(0.0,1.435,20.5)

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
	if OS.has_feature("web"):
		var loc=JavaScriptBridge.get_interface("location")
		var options := PackedStringArray() if loc == null else String(loc.search).trim_prefix("?").split("&")
		linea = not options.has("art=classic")
		perftest = options.has("perf=1")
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
	water_v2.coastal.plunge.whole_sea = not "--free-surf" in OS.get_cmdline_user_args()
	# The sandbox begins on dry sand, with a normal set already approaching the reef.
	# Its clock, not the board, is advanced: the first face meets a paddler leaving shore.
	water_v2.coastal.plunge.origin = sim_time - (14.75 if water_v2.coastal.plunge.whole_sea else 0.0)
	ocean.whole_sea = water_v2.coastal.plunge.whole_sea
	for mat in _water_materials:
		mat.set_shader_parameter("whitecaps",1.0 if ocean.whole_sea else 0.0)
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
	# Forgiving handling is the game. `--free-surf` keeps the strict simulation.
	var easy := not "--free-surf" in OS.get_cmdline_user_args()
	rider.easy_handling = easy
	chase.set_arcade_framing(easy)
	surfer.set_arcade_pose(easy)
	rider.set_wave_field(water_v2)
	rider.enable_physical_water(water_v2.fluid_segments)
	rider.set_ground_height(coast.sample_ground)
	# Keep the original conditions of the strict reference replays.
	rider.position = BEACH_START if easy else Vector3(0.0,0.42,6.0)
	for node in [coast,ocean,breaker,spray,rider,chase,sound,pause_menu]:
		add_child(node)
	if easy:
		var fx := ARCADE_FX.new()
		add_child(fx)
		fx.bind(rider, chase)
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
	chase.current = true
	chase.reset_chase(rider.global_position,Vector3.FORWARD,&"walk")
	chase.set_tube_roof(breaker.roof_at)
	chase.set_surface_height(func(xz:Vector2) -> float:
		return maxf(coast.sample_ground(xz.x,xz.y),water_v2.sample_height(xz.x,xz.y,sim_time))
	)
	chase.set_shell_probe(func(p:Vector3,radius:float,lead:float) -> bool:
		return water_v2.shell_contact(p,sim_time+lead,radius)
	)
	pause_menu.host.draw.connect(_draw_gesture)
	chase.set_zoom_factor(pause_menu.zoom_factor)
	pause_menu.zoom_changed.connect(chase.set_zoom_factor)
	rider.set_board_profile(pause_menu.board)
	pause_menu.board_selected.connect(rider.set_board_profile)
	pause_menu.restart_requested.connect(_restart)
	pause_menu.muted_toggled.connect(sound.set_muted)
	pause_menu.paused_toggled.connect(func(value:bool) -> void:
		rider.set_controls_enabled(not value)
		pause_menu.host.queue_redraw()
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
		rider.set_camera_heading(chase.steering_heading())
		rider.advance(elapsed,sim_time)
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


# Keep the shaded footprint off the mesh until the physical hull is wet.
const DRY_HULL := Transform3D(Basis.IDENTITY, Vector3(0, -8192, 0))
var _hull_was_wet := true
var _guide_visible := false

# Draw behind the menu without adding a touch target. The dot marks neutral
# even when a long swipe has moved it away from the original press.
func _draw_gesture() -> void:
	var gesture := rider._gesture
	if not gesture.active() or get_tree().paused or rider.state != &"surf":
		return
	var canvas := pause_menu.host
	var center := gesture.origin
	var direction := gesture.guide_vector()
	var radius := gesture.radius
	var ink := Color(0.03, 0.13, 0.16, 0.4)
	var foam := Color(0.94, 1.0, 0.96, 0.75)
	var accent := Color("79ffdc") if rider.jump_armed else foam
	canvas.draw_circle(center, radius, ink, false, 3.0, true)
	canvas.draw_circle(center, radius, foam, false, 1.0, true)
	canvas.draw_circle(center, 5.0, ink, true, -1.0, true)
	canvas.draw_circle(center, 3.0, accent, true, -1.0, true)
	if direction.length_squared() > .01:
		var tip := center + direction * radius
		canvas.draw_line(center, tip, ink, 5.0, true)
		canvas.draw_line(center, tip, accent, 2.0, true)
		canvas.draw_circle(tip, 5.0, accent, true, -1.0, true)

func _apply_world(delta:float, hold_water_uploads := false) -> void:
	var p: Vector3 = rider.global_position
	var heading: Vector3 = -rider.global_transform.basis.z
	heading.y = 0.0
	heading = Vector3.FORWARD if heading.length_squared() < 0.01 else heading.normalized()
	var v: Vector3 = rider.velocity
	var state: StringName = rider.state
	if delta > 0.0:
		var guiding := state == &"surf" and rider._gesture.active()
		if guiding or _guide_visible:
			pause_menu.host.queue_redraw()
		_guide_visible = guiding
		pause_menu.first_ride.observe(delta,state,rider.jump_armed)
	if hold_water_uploads:
		_water_draw_pending = true
	else:
		_sync_ocean(p)
	var effects_started := _perf_time()
	for mat in _water_materials:
		mat.set_shader_parameter("ocean_time",sim_time)
	var hull_wet := state == &"surf" and rider.physical_wetted_fraction > .01
	if hull_wet or _hull_was_wet:
		var frame: Transform3D = rider.global_transform.affine_inverse() if hull_wet else DRY_HULL
		var wash := sqrt(clampf(rider.physical_planing,0.,1.)) if hull_wet else 0.
		for i in 2:
			_water_materials[i].set_shader_parameter("hull_from_world",frame)
			_water_materials[i].set_shader_parameter("rail_wash",wash)
	_hull_was_wet = hull_wet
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
	if event is InputEventKey and event.pressed and not event.echo:
		sound.start()
	var mouse: bool = event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT
	var touch: bool = event is InputEventScreenTouch and event.pressed
	if mouse or touch:
		sound.start()


## Return to a fresh beach session, with the same persisted settings.
func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
