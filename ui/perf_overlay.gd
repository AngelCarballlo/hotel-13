extends CanvasLayer
## Opt-in developer HUD. CPU stages are wall-clock work, not GPU timings.

enum Stage { SOLVER, BREAKER, RIDER, CAMERA, EFFECTS, SHEET_DRAW, OCEAN_SYNC, PHYSICS, COUNT }

var _samples_ms := PackedFloat64Array()
var _stage_usec := PackedInt64Array()
var _counts := PackedInt64Array()
var _window_usec := 0
var _frame_usec := 0
var _label := Label.new()
var _panel := PanelContainer.new()
var _browser: JavaScriptObject


func _ready() -> void:
	layer = 90
	_stage_usec.resize(Stage.COUNT)
	_counts.resize(Stage.COUNT)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03,0.07,0.09,0.86)
	style.set_corner_radius_all(4)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]:
		style.set_content_margin(side,6.0)
	_panel.add_theme_stylebox_override("panel",style)
	_label.name = "PerformanceMetrics"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size",12)
	_label.text = "PERF…"
	add_child(_panel)
	_panel.add_child(_label)
	if OS.has_feature("web"):
		_browser = JavaScriptBridge.get_interface("window")
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var ratio := 1.0
	var safe := Vector2.ZERO
	var span := get_viewport().get_visible_rect().size
	if _browser != null:
		var document = _browser.document
		var canvas = document.getElementById("canvas")
		if canvas != null:
			ratio = span.x / maxf(float(canvas.getBoundingClientRect().width),1.0)
		var style = _browser.getComputedStyle(document.documentElement)
		safe = Vector2(str(style.getPropertyValue("--surf-safe-left")).to_float(),
			str(style.getPropertyValue("--surf-safe-top")).to_float())
	elif OS.has_feature("mobile"):
		ratio = clampf(DisplayServer.screen_get_dpi()/160.0,1.0,4.0)
		safe = Vector2(DisplayServer.get_display_safe_area().position)/ratio
	_panel.scale = Vector2.ONE*ratio
	# Stay out of the surfista/camera centre and clear edge notches.
	_panel.position = (safe+Vector2(6.0,6.0))*ratio


func record(stage: int, spent_usec: int) -> void:
	_stage_usec[stage] += spent_usec
	_counts[stage] += 1


func record_water(solver_usec: int, breaker_usec: int) -> void:
	record(Stage.SOLVER,solver_usec)
	record(Stage.BREAKER,breaker_usec)


func _mean_ms(stage: int) -> float:
	return float(_stage_usec[stage])*0.001/float(maxi(_counts[stage],1))


func _percentile(samples: PackedFloat64Array, p: float) -> float:
	return samples[clampi(ceili(float(samples.size())*p)-1,0,samples.size()-1)]


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		_frame_usec = 0
		_samples_ms.clear()
		_stage_usec.fill(0)
		_counts.fill(0)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _frame_usec == 0:
		_frame_usec = now
		_window_usec = now
		return
	_samples_ms.append(float(now-_frame_usec)*0.001)
	_frame_usec = now
	if now-_window_usec < 1000000:
		return
	_samples_ms.sort()
	var p50 := _percentile(_samples_ms,0.50)
	var p95 := _percentile(_samples_ms,0.95)
	var cpu := _mean_ms(Stage.PHYSICS)
	var solver := _mean_ms(Stage.SOLVER)
	var wave := _mean_ms(Stage.BREAKER)
	var rider := _mean_ms(Stage.RIDER)
	var camera := _mean_ms(Stage.CAMERA)
	var fx := _mean_ms(Stage.EFFECTS)
	var upload := _mean_ms(Stage.OCEAN_SYNC)
	var sheet := _mean_ms(Stage.SHEET_DRAW)
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var root := get_viewport()
	var frame_size := Vector2(get_window().size)
	var scene_size := frame_size*root.scaling_3d_scale
	_label.text = ("PERF · %.1f / %.1f ms p50/p95\n" +
		"Física CPU %.2f ms/tick\n" +
		"Solver %.2f · ruptura %.2f ms\n" +
		"Surfista %.2f · cámara %.2f · otros %.2f ms\n" +
		"Subida: océano %.2f · lámina %.2f ms/envío\n" +
		"%d draws · ~%d vértices (3× prim.)\n" +
		"3D ~%d×%d · HUD %d×%d") % [p50,p95,cpu,solver,wave,rider,camera,fx,upload,sheet,draws,primitives*3,
			int(scene_size.x),int(scene_size.y),int(frame_size.x),int(frame_size.y)]
	if _browser != null:
		# Export numbers to Web QA without logging every frame or loading browser helpers.
		_browser.marDeFondoPerf = JSON.stringify({"frame_p50_ms":p50,"frame_p95_ms":p95,
			"physics_ms":cpu,"solver_ms":solver,"breaker_ms":wave,"rider_ms":rider,"camera_ms":camera,"effects_ms":fx,
			"ocean_sync_ms":upload,"sheet_upload_ms":sheet,"draw_calls":draws,"primitives":primitives,"frame_count":_samples_ms.size(),
			"physics_ticks":_counts[Stage.PHYSICS],"scene_width":scene_size.x,"scene_height":scene_size.y,
			"frame_width":frame_size.x,"frame_height":frame_size.y})
	_samples_ms.clear()
	_stage_usec.fill(0)
	_counts.fill(0)
	_window_usec = now
