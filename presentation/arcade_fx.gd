extends Node3D
## Game feel for the arcade ride: a tall spray plume behind the board, a burst
## on takeoff and touchdown and a lens punch.

var _rider
var _chase
var _wake: CPUParticles3D
var _burst: CPUParticles3D
var _air := 0.0

func bind(rider, chase) -> void:
	_rider = rider
	_chase = chase
	_wake = _spray(220, 0.9, false)
	_burst = _spray(260, 1.2, true)
	rider.state_changed.connect(_changed)
	rider.landed.connect(_landed)

func _spray(count: int, life: float, once: bool) -> CPUParticles3D:
	var dot := GradientTexture2D.new()
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.gradient = Gradient.new()
	dot.gradient.colors = PackedColorArray([Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = dot
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.42
	quad.material = mat
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(0.85, 0.96, 1, 0)])
	var p := CPUParticles3D.new()
	p.mesh = quad
	p.amount = count
	p.lifetime = life
	p.one_shot = once
	p.explosiveness = 0.92 if once else 0.0
	p.local_coords = false
	p.emitting = false
	p.color_ramp = fade
	p.gravity = Vector3(0, -9.8, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.45 if once else 0.18
	p.direction = Vector3.UP
	p.spread = 70.0 if once else 28.0
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.6
	add_child(p)
	return p

func _splash(strength: float) -> void:
	_burst.position = _rider.position
	_burst.initial_velocity_min = 2.0
	_burst.initial_velocity_max = 4.0 + 6.0 * strength
	_burst.restart()

func _changed(previous: StringName, current: StringName) -> void:
	if previous == &"surf" and current == &"air":
		_air = 0.0
		# Tiny gaps over chop are not a jump.
		if _rider.velocity.y > 3.0:
			_splash(0.8)
			_chase.punch(5.0)

func _landed(impact: float, _clean: bool) -> void:
	if _air < 0.7: return
	_splash(clampf(impact / 8.0, 0.4, 1.0))
	_chase.punch(8.0)
	if _rider.haptics_enabled and OS.has_feature("mobile"):
		Input.vibrate_handheld(35)

func _process(dt: float) -> void:
	if _rider == null: return
	if _rider.state == &"air":
		_air += dt
	var v: Vector3 = _rider.velocity
	var speed := Vector2(v.x, v.z).length()
	var carving: bool = _rider.state == &"surf" and speed > 5.0
	_wake.emitting = carving
	if carving:
		var back: Vector3 = -_rider.heading
		var turn: float = absf(_rider.lean)
		_wake.position = _rider.position + back * 0.8 + Vector3.UP * 0.1
		_wake.direction = (back * 0.5 + Vector3.UP).normalized()
		# Hard carves throw a much taller fan than a straight line.
		_wake.initial_velocity_min = 1.0 + turn * 2.0
		_wake.initial_velocity_max = 2.0 + speed * 0.18 + turn * 5.0
