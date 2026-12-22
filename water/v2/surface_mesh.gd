extends MeshInstance3D
## Fixed indexed lattice exposed to both water materials, with exactly one
## displacement source: a nearest, uncompressed RGBA8 copy of the committed
## hydraulic tick. RG is height [-16,16] m; BA is column depth [0,96] m, each
## high byte first. The depth cap is optical only. Lip geometry is separate.
## UV addresses texel centres; CUSTOM0 distances x-/x+/z-/z+ recover normals
## from physical neighbours, including across the exact shared shore seam.

const Bed := preload("res://water/v2/coast_bed.gd")
const SHORE_Z := -6.0
const SNAP := 6.0
const Z_FINE := 0.32
const Z_HALF_COUNT := 19
const HEIGHT_MIN := -16.0
const HEIGHT_SPAN := 32.0
const DEPTH_CAP := 96.0
const SHORE_ROWS := [-4.5, -3.3, -2.3, -1.5, -0.9, -0.35, 0.0, 0.4,
	0.9, 1.6, 2.5, 3.8, 5.6, 8.5, 13.0, 20.0]


class Section:
	var start_row: int
	var rows: int
	var position_stride: int
	var position_offset: int
	var attribute_stride: int
	var uv_offset: int
	var custom_offset: int
	var color_offset: int
	var vertices: PackedByteArray
	var attributes: PackedByteArray


const CoastalState = preload("res://water/v2/coastal_state.gd")
var _source: RefCounted
var _parts: Array[Section] = []
var _array_mesh: ArrayMesh
var _image: Image
var _texture: ImageTexture
var _bytes := PackedByteArray()
var _xs := PackedFloat64Array()
var _world_xs := PackedFloat64Array()
var _zs := PackedFloat64Array()
var _beds := PackedFloat64Array()
var _row := PackedVector2Array()
var _cache_anchor := Vector2(INF, INF)
var _anchor := Vector2(INF, INF)
var _epoch := -1


func configure(source: RefCounted, surface: ShaderMaterial, shore: ShaderMaterial) -> bool:
	if source == null or not source.has_method("render_row") or surface == null or shore == null:
		return false
	_source = source
	_epoch = -1
	_anchor = Vector2(INF, INF)
	_cache_anchor = Vector2(INF, INF)
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Keep the nearest nine metres at full collision precision, then
	# gradually spread existing columns around the finite breaker. Going
	# directly from 16.5 m to 42 m undersampled the curved outgoing shoulder.
	var ring := PackedFloat64Array([.0,1.5,3.,4.5,6.,7.5,9.,11.25,14.25,18.25,23.5,30.5,42.,86.,330.,1320.])
	_xs.clear()
	for i in range(ring.size()-1,0,-1): _xs.append(-ring[i])
	_xs.append_array(ring)
	_layout(-24.0)
	var deep_rows := _zs.size() - SHORE_ROWS.size()
	_world_xs.resize(_xs.size())
	_row.resize(_xs.size())
	_beds.resize(_xs.size() * _zs.size())
	_bytes.resize(_beds.size() * 4)
	_bytes.fill(0)
	_image = Image.create_from_data(_xs.size(), _zs.size(), false, Image.FORMAT_RGBA8, _bytes)
	_texture = ImageTexture.create_from_image(_image)
	for material in [surface, shore]:
		material.set_shader_parameter("mapped_hydro", true)
		material.set_shader_parameter("hydro_map", _texture)
		material.set_shader_parameter("hydro_texel", Vector2(1.0 / _xs.size(), 1.0 / _zs.size()))
	_array_mesh = ArrayMesh.new()
	_parts.clear()
	_add_section(0, deep_rows, surface)
	_add_section(deep_rows - 1, SHORE_ROWS.size() + 1, shore) # exact same seam data
	mesh = _array_mesh
	return true


func field_epoch() -> int:
	return _epoch


## Call after hydrodynamics commit. Focus is (world x, world z). Geometry
## changes only if z snaps to a new lattice; an ordinary tick only uploads the
## shared byte texture. Position and material epochs publish together.
func sync(epoch: int, focus: Vector2) -> bool:
	if _source == null or epoch < 0 or not focus.is_finite() or _source.get("tick") != epoch:
		return false
	var anchor := Vector2(snappedf(focus.x, SNAP), minf(snappedf(focus.y, SNAP), -24.0))
	# Concentrate the same mobile grid budget on the travelling face.
	if _source is CoastalState and _source.plunge:
		var crest:float = _source.plunge.crest(anchor.x,epoch*_source.step_seconds)
		anchor.y = clampf(snappedf(crest+1.6,1.92),-55.68,-12.48)
	if _epoch == epoch and _anchor == anchor:
		return true
	if _cache_anchor != anchor:
		_cache_bed(anchor)

	var m := _xs.size()
	var n := _zs.size()
	var k := 0
	var coastal := _source as CoastalState
	for iz in n:
		var row: PackedVector2Array
		if coastal != null:
			if not coastal.render_row_into(_world_xs, _zs[iz], _beds, iz * m, _row):
				return false
			row = _row
		else:
			row = _source.render_row(_world_xs, _zs[iz], _beds, iz * m)
			if row.size() != m:
				return false
		for data in row:
			if not data.is_finite() or data.y < 0.0:
				return false
			# One little-endian uint write produces R=MSB(y), G=LSB(y),
			# B=MSB(depth), A=LSB(depth). Shader sampling has no sRGB transform.
			var yy := roundi(clampf((data.x - HEIGHT_MIN) / HEIGHT_SPAN, 0.0, 1.0) * 65535.0)
			var dd := roundi(clampf(data.y / DEPTH_CAP, 0.0, 1.0) * 65535.0)
			_bytes.encode_u32(k, (yy >> 8) | ((yy & 255) << 8) | ((dd >> 8) << 16) | ((dd & 255) << 24))
			k += 4

	if anchor.y != _anchor.y:
		_upload_layout(anchor.y)
	if anchor != _anchor:
		if is_inside_tree():
			global_position = Vector3(anchor.x, 0.0, anchor.y)
		else:
			position = Vector3(anchor.x, 0.0, anchor.y)
	_image.set_data(m, n, false, Image.FORMAT_RGBA8, _bytes)
	_texture.update(_image)
	_anchor = anchor
	_epoch = epoch
	visible = true
	return true


func _layout(centre: float) -> void:
	_zs = PackedFloat64Array([centre - 1710.0, centre - 480.0, centre - 160.0, centre - 52.0, centre - 22.0])
	var dz := Z_FINE if _source is CoastalState and _source.plunge else .5
	for i in range(-Z_HALF_COUNT, Z_HALF_COUNT + 1):
		_zs.append(centre + i * dz)
	for i in range(1, 7):
		_zs.append(lerpf(centre + Z_HALF_COUNT * dz, SHORE_Z, i / 6.0))
	_zs.append_array(PackedFloat64Array(SHORE_ROWS))


func _cache_bed(anchor: Vector2) -> void:
	if _cache_anchor.y != anchor.y:
		_layout(anchor.y)
	for ix in _xs.size():
		_world_xs[ix] = anchor.x + _xs[ix]
	var nx := _xs.size()
	for iz in _zs.size():
		var row := iz * nx
		var z := _zs[iz]
		for ix in nx:
			_beds[row + ix] = Bed.height(_world_xs[ix], z)
	_cache_anchor = anchor


func _add_section(start_row: int, rows: int, material: ShaderMaterial) -> void:
	var m := _xs.size()
	var n := m * rows
	var positions := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var spacing := PackedFloat32Array()
	positions.resize(n)
	uvs.resize(n)
	colors.resize(n)
	colors.fill(Color(0.0, 0.0, 0.0, 1.0))
	spacing.resize(n * 4)
	var indices := PackedInt32Array()
	indices.resize(6 * (m - 1) * (rows - 1))
	var k := 0
	for j in rows - 1:
		for i in m - 1:
			var a := j * m + i
			indices[k] = a
			indices[k + 1] = a + 1
			indices[k + 2] = a + m
			indices[k + 3] = a + 1
			indices[k + 4] = a + m + 1
			indices[k + 5] = a + m
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = spacing
	arrays[Mesh.ARRAY_INDEX] = indices
	var slot := _parts.size()
	var format_flags := Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	_array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format_flags)
	_array_mesh.surface_set_material(slot, material)
	var fmt := _array_mesh.surface_get_format(slot)
	var part := Section.new()
	part.start_row = start_row
	part.rows = rows
	part.position_stride = RenderingServer.mesh_surface_get_format_vertex_stride(fmt, n)
	part.position_offset = RenderingServer.mesh_surface_get_format_offset(fmt, n, Mesh.ARRAY_VERTEX)
	part.attribute_stride = RenderingServer.mesh_surface_get_format_attribute_stride(fmt, n)
	part.uv_offset = RenderingServer.mesh_surface_get_format_offset(fmt, n, Mesh.ARRAY_TEX_UV)
	part.color_offset = RenderingServer.mesh_surface_get_format_offset(fmt, n, Mesh.ARRAY_COLOR)
	part.custom_offset = RenderingServer.mesh_surface_get_format_offset(fmt, n, Mesh.ARRAY_CUSTOM0)
	part.vertices.resize(n * part.position_stride)
	part.attributes.resize(n * part.attribute_stride)
	# Positions X, UV, color and X-neighbour distances are independent of
	# the moving crest anchor. Seed them once, not on layout snaps.
	for j in rows:
		var vz := (start_row + j + 0.5) / _zs.size()
		for ix in m:
			var i := j * m + ix
			var x := _xs[ix]
			var v := i * part.position_stride + part.position_offset
			var a := i * part.attribute_stride
			var c := a + part.custom_offset
			part.vertices.encode_float(v, x)
			part.attributes.encode_u32(a + part.color_offset, 0xff000000)
			part.attributes.encode_float(a + part.uv_offset, (ix + 0.5) / m)
			part.attributes.encode_float(a + part.uv_offset + 4, vz)
			part.attributes.encode_float(c, x - _xs[ix - 1] if ix > 0 else 0.0)
			part.attributes.encode_float(c + 4, _xs[ix + 1] - x if ix + 1 < m else 0.0)
	_parts.append(part)


func _upload_layout(centre: float) -> void:
	var nx := _xs.size()
	var nz := _zs.size()
	for slot in _parts.size():
		var part := _parts[slot]
		var i := 0
		for iz in range(part.start_row, part.start_row + part.rows):
			var z := _zs[iz]
			var zm := z - _zs[iz - 1] if iz > 0 else 0.0
			var zp := _zs[iz + 1] - z if iz + 1 < nz else 0.0
			for ix in nx:
				var v := i * part.position_stride + part.position_offset
				var c := i * part.attribute_stride + part.custom_offset
				part.vertices.encode_float(v + 8, z - centre)
				part.attributes.encode_float(c + 8, zm)
				part.attributes.encode_float(c + 12, zp)
				i += 1
		_array_mesh.surface_update_vertex_region(slot, 0, part.vertices)
		_array_mesh.surface_update_attribute_region(slot, 0, part.attributes)
	_array_mesh.custom_aabb = AABB(Vector3(_xs[0], HEIGHT_MIN, _zs[0] - centre),
		Vector3(_xs[-1] - _xs[0], HEIGHT_SPAN, _zs[-1] - _zs[0]))
