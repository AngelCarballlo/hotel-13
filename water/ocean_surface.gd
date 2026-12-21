extends Node3D
## A camera/rider-following lattice. Heights and breaking history are sampled from
## the gameplay field, never re-simulated in a visual shader. Between snapshots
## the vertex shader blends the two enclosing physical times (no frame delay).
const DEEP_SHADER := preload("res://water/ocean.gdshader")
const CURL_SHADER := preload("res://water/curl.gdshader")
const SHOAL_SHADER := preload("res://water/shallows.gdshader")
const PATTERN := preload("res://water/capillary_lace.png")
const SNAPSHOT_DT := 1.0 / 10.0
const LAND_EDGE := 9.0
const SHOAL_START := -16.0
const SNAP := 8.0
const UNSET := -100000000
const WAKE_SAMPLES := 7

var _field: Script
var _source_has_break := false
var _source_has_column := false
var _source_has_roof := false
var _roof_pixels := PackedFloat32Array() # one cross section per x and sample instant
var _roof_image: Image
var _roof_texture: ImageTexture
var _sprays: Array[CPUParticles3D] = []
var _impact_spray: CPUParticles3D
var _droplet: SphereMesh
var _spray_tail := Vector2.ZERO
var _travel := Vector3.RIGHT
var _grid: MeshInstance3D
var _deep: ShaderMaterial
var _shoal: ShaderMaterial
var _lip: ShaderMaterial
var _materials: Array[ShaderMaterial] = []
var _xs := PackedFloat32Array()
var _zs := PackedFloat32Array()
var _pixels := PackedFloat32Array() # RF frames 0,1, foam frames 0,1
var _height_image: Image
var _height_texture: ImageTexture
var _anchor := Vector2(INF, INF)
var _focus := Vector2(0, -26)
var _frame := UNSET
var _rider := Vector3.ZERO
var _rider_speed := 0.0
var _rider_active := false
var _wake_positions := PackedVector2Array()
var _wake_times := PackedFloat32Array()
var _wake_strengths := PackedFloat32Array()
var _wake_head := -1
var _last_wake_t := -1000.0
var _last_clock := -1000.0

func set_field(field: Script) -> void:
	_setup()
	_field = field
	_source_has_break = field != null and field.has_method("crest_z") and field.has_method("breaker_strength")
	_source_has_column = field != null and field.has_method("prepare_column") and field.has_method("height_in_column")
	_source_has_roof = field != null and field.has_method("break_section")
	if not _source_has_roof:
		_roof_pixels.fill(0.0)
		_roof_image.fill(Color(0,0,0,0))
		_roof_texture.update(_roof_image)
	_frame = UNSET

## At the paused stage's existing clock, replace both physical snapshots and
## forget trails from the old sea. Camera and rider state are untouched.
func reanchor_waves(t: float) -> void:
	_frame = UNSET
	_clear_wake_history()
	_last_clock = -1000.0
	if _impact_spray != null:
		_impact_spray.restart()
		_impact_spray.emitting = false
	apply_time(t)

func _ready() -> void:
	_setup()

func _setup() -> void:
	if _grid != null:
		return
	# Fine regular cells at the rider, then exponentially wider rings to a horizon
	# beyond the camera's fog plane. The patch can follow indefinitely offshore.
	_xs = _axis(17, 1.24)
	_zs = _axis(25, 0.82)
	_pixels.resize(_xs.size() * _zs.size() * 4)
	_height_image = Image.create_empty(_xs.size(), _zs.size(), false, Image.FORMAT_RGBAF)
	_height_texture = ImageTexture.create_from_image(_height_image)
	_roof_pixels.resize(_xs.size()*2*4)
	_roof_image=Image.create_empty(_xs.size(),2,false,Image.FORMAT_RGBAF)
	_roof_texture=ImageTexture.create_from_image(_roof_image)
	_deep = _make_mat(DEEP_SHADER, true)
	_shoal = _make_mat(SHOAL_SHADER, true)
	_lip = _make_mat(CURL_SHADER, false)
	_materials = [_deep, _shoal, _lip]
	_grid = MeshInstance3D.new()
	_grid.name = "OceanGrid"
	_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_grid)
	_wake_positions.resize(WAKE_SAMPLES)
	_wake_times.resize(WAKE_SAMPLES)
	_wake_times.fill(-1000.0)
	_wake_strengths.resize(WAKE_SAMPLES)
	_setup_spray()

func _make_mat(shader: Shader, sample_grid: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("pattern_tex", PATTERN)
	mat.set_shader_parameter("height_frames", _height_texture)
	mat.set_shader_parameter("roof_columns", _roof_texture)
	mat.set_shader_parameter("cell_texel", Vector2(1.0 / _xs.size(), 1.0 / _zs.size()))
	mat.set_shader_parameter("sample_grid", sample_grid)
	return mat

func _axis(side_cells: int, step: float) -> PackedFloat32Array:
	var side := PackedFloat32Array()
	for i in range(1, side_cells + 1):
		side.push_back(i * step)
	var outer := side[side.size()-1]
	for gap in [1.7, 2.1, 2.6, 3.2, 4.3, 5.8, 8.0, 12.0, 19.0, 30.0, 51.0, 85.0, 146.0, 245.0, 475.0, 910.0]:
		outer += float(gap)
		side.push_back(outer)
	var axis := PackedFloat32Array()
	for i in range(side.size()-1, -1, -1):
		axis.push_back(-side[i])
	axis.push_back(0)
	axis.append_array(side)
	return axis

## Always call this even on the beach, using active=false when not riding.
func set_rider(world_pos: Vector3, speed: float, active: bool) -> void:
	_focus = Vector2(world_pos.x, minf(-22.0, world_pos.z))
	var track := Vector2(world_pos.x,world_pos.z)
	var step := track-_spray_tail
	if step.length_squared() > 0.0002 and step.length_squared()<9:
		_travel = Vector3(step.x,0,step.y).normalized()
	_spray_tail = track
	_rider = world_pos
	_rider_speed = speed
	_rider_active = active

## Material for geometry that already follows the ocean simulation, e.g. curling
## lip. COLOR.r = whitewater, g = barrel extent, b = sheet travel, a < 0.6 inside.
func water_material() -> Material:
	_setup()
	return _lip

func apply_time(t: float) -> void:
	if _field == null:
		return
	var desired := Vector2(snappedf(_focus.x, SNAP), snappedf(_focus.y, SNAP))
	var index := floori(t/SNAPSHOT_DT)
	var changed := desired != _anchor
	if changed:
		var old_z := _anchor.y
		_anchor = desired
		if old_z != desired.y:
			_build_grid()
		_grid.position = Vector3(_anchor.x, 0, _anchor.y)
	if changed or index != _frame:
		var advance := not changed and index == _frame + 1
		if not advance:
			_fill_snapshot(index * SNAPSHOT_DT, 0, false)
		_fill_snapshot((index+1) * SNAPSHOT_DT, 1, advance)
		_height_image.set_data(_xs.size(), _zs.size(), false, Image.FORMAT_RGBAF, _pixels.to_byte_array())
		_height_texture.update(_height_image)
		if _source_has_roof:
			_roof_image.set_data(_xs.size(),2,false,Image.FORMAT_RGBAF,_roof_pixels.to_byte_array())
			_roof_texture.update(_roof_image)
		_frame = index
	var blend := clampf(t / SNAPSHOT_DT - index, 0, 1)
	for mat in _materials:
		mat.set_shader_parameter("frame_blend", blend)
		mat.set_shader_parameter("ocean_time", t)
	_update_wake(t)
	_place_spray()

func _build_grid() -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var inv_span := PackedVector2Array()
	var dark := PackedColorArray()
	var deep_ids := PackedInt32Array()
	var light_ids := PackedInt32Array()
	var nx := _xs.size()
	var nz := _zs.size()
	for iz in nz:
		var z := minf(_zs[iz], LAND_EDGE-_anchor.y)
		var prev_z := minf(_zs[maxi(0,iz-1)], LAND_EDGE-_anchor.y)
		var next_z := minf(_zs[mini(nz-1,iz+1)], LAND_EDGE-_anchor.y)
		for ix in nx:
			points.push_back(Vector3(_xs[ix], 0, z))
			normals.push_back(Vector3.UP)
			dark.push_back(Color(0,0,0,1))
			uvs.push_back(Vector2((ix+0.5)/nx,(iz+0.5)/nz))
			inv_span.push_back(Vector2(1.0/maxf(0.001,_xs[mini(nx-1,ix+1)]-_xs[maxi(0,ix-1)]), 1.0/maxf(0.001,next_z-prev_z)))
			if ix == nx-1 or iz == nz-1 or z >= LAND_EDGE-_anchor.y:
				continue
			var a := iz*nx+ix
			var ids := light_ids if _anchor.y+_zs[iz+1] >= SHOAL_START else deep_ids
			ids.append_array(PackedInt32Array([a,a+1,a+nx,a+1,a+nx+1,a+nx]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = dark
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = inv_span
	var mesh := ArrayMesh.new()
	if deep_ids.size() > 0:
		arrays[Mesh.ARRAY_INDEX] = deep_ids
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count()-1, _deep)
	if light_ids.size() > 0:
		arrays[Mesh.ARRAY_INDEX] = light_ids
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count()-1, _shoal)
	_grid.mesh = mesh
	_grid.custom_aabb = AABB(Vector3(_xs[0], -20, _zs[0]), Vector3(_xs[-1]-_xs[0], 50, minf(_zs[-1],LAND_EDGE-_anchor.y)-_zs[0]))

func _fill_snapshot(t: float, target: int, advance: bool) -> void:
	var nx := _xs.size()
	var nz := _zs.size()
	for ix in nx:
		var x := _anchor.x + _xs[ix]
		var column := Vector4.ZERO
		if _source_has_column:
			column = _field.prepare_column(x,t)
		if _source_has_roof:
			var section = _field.break_section(x,t)
			var off: int=(target*nx+ix)*4
			if advance:
				for k in 3:
					_roof_pixels[ix*4+k]=_roof_pixels[off+k]
			_roof_pixels[off]=section.crest
			_roof_pixels[off+1]=section.rx
			_roof_pixels[off+2]=section.power*(1.0-section.collapse)
		var cz0 := -100000.0
		var cz1 := -100000.0
		var cz2 := -100000.0
		var s0 := 0.0
		var s1 := 0.0
		var s2 := 0.0
		if _source_has_break:
			cz0 = _field.crest_z(x,t)
			cz1 = _field.crest_z(x,t-0.8) + 0.44
			cz2 = _field.crest_z(x,t-1.9) + 1.05
			s0 = _field.breaker_strength(x,t)
			s1 = _field.breaker_strength(x,t-0.8)*0.46
			s2 = _field.breaker_strength(x,t-1.9)*0.21
		var last_height := 0.0
		var prev_z := -INF
		for iz in nz:
			var z := minf(_anchor.y+_zs[iz], LAND_EDGE)
			var off := (iz*nx+ix)*4
			if advance:
				_pixels[off] = _pixels[off+1]
				_pixels[off+2] = _pixels[off+3]
			if z != prev_z: # Already outside the shoreline: collapsed rows reuse the last sample.
				last_height = _field.height_in_column(column,z) if _source_has_column else _field.sample_height(x,z,t)
				prev_z = z
			_pixels[off+target] = last_height
			# Whitewater is laid down by current & older physical lips; older rafts
			# drift shoreward, broaden and fade, rather than scrolling a noise sheet.
			var a := (z-cz0)*1.05
			var b := (z-cz1)*0.69
			var c := (z-cz2)*0.50
			_pixels[off+2+target] = maxf(s0/(1.0+a*a),maxf(s1/(1.0+b*b),s2/(1.0+c*c)))

func _clear_wake_history() -> void:
	for mat in _materials:
		mat.set_shader_parameter("impact_stamp", Vector4(0,0,-1000,0))
	_wake_times.fill(-1000)
	_wake_strengths.fill(0)
	_last_wake_t = -1000.0
	_wake_head = -1

func _update_wake(t: float) -> void:
	if t < _last_clock:
		_clear_wake_history()
	var center := Vector2(_rider.x, _rider.z)
	var previous := _wake_positions[_wake_head] if _wake_head >= 0 else center
	var distance := center.distance_to(previous)
	var changed := false
	if _rider_active and _rider_speed > 1.0 and t-_last_wake_t >= 0.105 and (_wake_head < 0 or distance > 0.35):
		_wake_head = (_wake_head+1) % WAKE_SAMPLES
		_wake_positions[_wake_head] = center
		_wake_times[_wake_head] = t
		_wake_strengths[_wake_head] = clampf((_rider_speed-0.8)/6.0, 0,1)
		_last_wake_t = t
		changed = true
	if changed or t < _last_clock or _last_clock < -999.0:
		var stamps := PackedVector4Array()
		for i in WAKE_SAMPLES:
			var pos := _wake_positions[i]
			stamps.push_back(Vector4(pos.x,pos.y,_wake_times[i],_wake_strengths[i]))
		for mat in _materials:
			mat.set_shader_parameter("wake_points", stamps)
			mat.set_shader_parameter("wake_center", center)
	_last_clock = t


# Only forty-six small droplets at most: no GPU particles, no screen buffers.
func _setup_spray() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(.74,.87,.82,.78)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.roughness = .42
	mat.metallic_specular = .23
	_droplet = SphereMesh.new()
	_droplet.radial_segments = 5
	_droplet.rings = 1
	_droplet.radius = .028
	_droplet.height = .073
	_droplet.material = mat
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0,.22,.71,1.0])
	fade.colors = PackedColorArray([Color(.83,.94,1,.46),Color(1,1,1,.9),Color(.82,.93,.91,.72),Color(.8,.9,.9,0)])
	for id in ["SprayPort","SprayStarboard","ImpactSpray"]:
		var emitter := CPUParticles3D.new()
		var burst: bool = id == "ImpactSpray"
		emitter.name=id
		emitter.emitting=false
		emitter.one_shot=burst
		emitter.amount=18 if burst else 14
		emitter.explosiveness=.95 if burst else .06
		emitter.lifetime=.65 if burst else .38
		emitter.randomness=.45
		emitter.local_coords=false
		emitter.gravity=Vector3(0,-8,0)
		emitter.spread=53 if burst else 19
		emitter.initial_velocity_min=.9
		emitter.initial_velocity_max=3.1 if burst else 1.9
		emitter.scale_amount_min=.65 if burst else .53
		emitter.scale_amount_max=1.5 if burst else 1.18
		emitter.color_ramp=fade
		emitter.fixed_fps=20
		emitter.mesh=_droplet
		emitter.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(emitter)
		if burst:
			_impact_spray=emitter
		else:
			_sprays.append(emitter)

func _place_spray() -> void:
	var cross_rail := Vector3(-_travel.z,0,_travel.x)
	for idx in _sprays.size():
		var jet := _sprays[idx]
		var enabled := _rider_active and _rider_speed > 2.0
		if not enabled:
			jet.emitting=false
			continue
		var side := -1.0 if idx == 0 else 1.0
		var rail := side*cross_rail
		jet.position=_rider+Vector3.UP*.045+rail*.24-_travel*.55
		jet.direction=(rail*.73-_travel*.48+Vector3.UP*.64).normalized()
		jet.initial_velocity_min=.6+_rider_speed*.08
		jet.initial_velocity_max=1.1+minf(_rider_speed,15.0)*.20
		jet.emitting=true

## Trigger from the real landing/wipeout event (impact relative to the moving face).
func notify_impact(world_pos: Vector3, impact_mps: float) -> void:
	_setup()
	if impact_mps < 1.0:
		return
	var intensity := clampf(impact_mps/7.0,.12,1.0)
	var stamp := Vector4(world_pos.x,world_pos.z,maxf(0,_last_clock),intensity)
	for mat in _materials:
		mat.set_shader_parameter("impact_stamp", stamp)
	_impact_spray.position=world_pos+Vector3.UP*.05
	_impact_spray.direction=Vector3.UP
	_impact_spray.initial_velocity_min=1.2+intensity
	_impact_spray.initial_velocity_max=2.3+2.6*intensity
	_impact_spray.restart()
	_impact_spray.emitting=true
