extends MeshInstance3D
## Fixed indexed lattice exposed to both water materials, with exactly one
## displacement source: a nearest, uncompressed RGBA8 copy of the committed
## hydraulic tick. RG is height [-40,40] m; BA is column depth [0,96] m, each
## high byte first. The depth cap is optical only. Lip geometry is separate.
## UV addresses texel centres; CUSTOM0 distances x-/x+/z-/z+ recover normals
## from physical neighbours, including across the exact shared shore seam.

const Bed := preload("res://water/v2/coast_bed.gd")
const SHORE_Z := -6.0
const SNAP := 6.0
const Z_HALF_COUNT := 19
const RIDER_ROWS := 5
const HEIGHT_MIN := -40.0
const HEIGHT_SPAN := 80.0
const DEPTH_CAP := 96.0
const SHORE_ROWS := [-5.3, -4.7, -4.1, -3.4, -2.3, -1.2, -0.4, 0.0,
	0.7, 2.0, 4.0, 8.5, 20.0]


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
## Denser far field so open-sea crests are drawn, not just simulated.
var whole_sea := false
const OPEN_ROW := 5.0
const OPEN_FAR := -430.0
var _parts: Array[Section] = []
var _array_mesh: ArrayMesh
var _image: Image
var _texture: ImageTexture
var _bytes := PackedByteArray()
var _xs := PackedFloat64Array()
var _world_xs := PackedFloat64Array()
var _zs := PackedFloat64Array()
var _beds := PackedFloat64Array()
var _atlas := PackedVector2Array()
var _cached_fronts := Vector2(INF, INF)
var _published_fronts := Vector2(INF, INF)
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
	_cached_fronts = Vector2(INF, INF)
	_published_fronts = Vector2(INF, INF)
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Keep the nearest nine metres at full collision precision, then
	# gradually spread existing columns around the finite breaker. Going
	# directly from 16.5 m to 42 m undersampled the curved outgoing shoulder.
	var ring := PackedFloat64Array([.0,1.,2.,3.2,4.7,6.6,8.7,10.8,12.7,14.7,17.,20.5,30.5,60.,260.,1320.])
	if whole_sea:
		ring = PackedFloat64Array([.0,1.,2.,3.2,4.7,6.6,8.7,10.8,12.7,14.7,17.,20.5,25.,30.5,38.,47.,58.,71.,87.,106.,130.,170.,260.,1320.])
	_xs.clear()
	for i in range(ring.size()-1,0,-1): _xs.append(-ring[i])
	_xs.append_array(ring)
	_layout(-24.0)
	var deep_rows := _zs.size() - SHORE_ROWS.size()
	_world_xs.resize(_xs.size())
	_atlas.resize(_xs.size() * _zs.size())
	_beds.resize(_xs.size() * _zs.size())
	_bytes.resize(_beds.size() * 4)
	_bytes.fill(0)
	_image = Image.create_from_data(_xs.size(), _zs.size(), false, Image.FORMAT_RGBA8, _bytes)
	_texture = ImageTexture.create_from_image(_image)
	for material in [surface, shore]:
		material.set_shader_parameter("mapped_hydro", true)
		material.set_shader_parameter("hydro_height_range", Vector2(HEIGHT_MIN, HEIGHT_SPAN))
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
	var fronts := Vector2(INF, INF)
	var t := 0.0
	if _source is CoastalState and _source.plunge:
		t = epoch * _source.step_seconds
		var first: float = _source.plunge.crest(anchor.x, t)
		var second: float = _source.plunge.crest(anchor.x, t, 1)
		# Follow one phase key, not two interleaved snap clocks for the
		# same train. Keep the true packet spacing, including the opening.
		var step := 2.0 if _source.plunge.packet_id(anchor.x,t) <= 0 else 3.0
		var snapped_front := snappedf(first, step)
		fronts = Vector2(snapped_front, snapped_front + snappedf(second-first,step))
		anchor.y = clampf(snappedf(focus.y, 2.0), -340.0 if whole_sea else -144.0, -9.0) # move the short contact stencil with the board
	if _epoch == epoch and _anchor == anchor and _published_fronts == fronts:
		return true
	if _cache_anchor != anchor or _cached_fronts != fronts:
		_cache_bed(anchor, fronts, t)

	var m := _xs.size()
	var n := _zs.size()
	var coastal := _source as CoastalState
	if coastal != null:
		if not coastal.render_atlas_into(_world_xs, _zs, _beds, _atlas) or not _encode_samples(_atlas, 0):
			return false
	else:
		for iz in n:
			var row: PackedVector2Array = _source.render_row(_world_xs, _zs[iz], _beds, iz * m)
			if row.size() != m or not _encode_samples(row, iz * m * 4):
				return false

	if anchor.y != _anchor.y or fronts != _published_fronts:
		_upload_layout(anchor.y)
	if anchor != _anchor:
		if is_inside_tree():
			global_position = Vector3(anchor.x, 0.0, anchor.y)
		else:
			position = Vector3(anchor.x, 0.0, anchor.y)
	_image.set_data(m, n, false, Image.FORMAT_RGBA8, _bytes)
	_texture.update(_image)
	_anchor = anchor
	_published_fronts = fronts
	_epoch = epoch
	visible = true
	return true


func _encode_samples(samples: PackedVector2Array, k: int) -> bool:
	for data in samples:
		if not data.is_finite() or data.y < 0.0:
			return false
		# Little-endian uint: R/G is height high/low; B/A is depth high/low.
		var yy := roundi(clampf((data.x - HEIGHT_MIN) / HEIGHT_SPAN, 0.0, 1.0) * 65535.0)
		var dd := roundi(clampf(data.y / DEPTH_CAP, 0.0, 1.0) * 65535.0)
		_bytes.encode_u32(k, (yy >> 8) | ((yy & 255) << 8) | ((dd >> 8) << 16) | ((dd & 255) << 24))
		k += 4
	return true


## Keep the 31×66 atlas: redistribute shallow, almost planar sand rows
## to the offshore bank, and keep metre spacing where the swash runs down.
## Arc length in this sampling measure is uniform: bands can overlap or
## move beyond the shore without duplicate/reversed rows or topology swaps.
func _train_layout(fronts: Vector2, x: float, t: float, focus_z: float) -> void:
	const FAR := -150
	const BANK_END := -11
	const BANK_INTERVALS := 39
	_zs = PackedFloat64Array([-1734.0, -504.0, -184.0, float(FAR)])
	var arc := PackedFloat64Array()
	arc.resize(BANK_END-FAR+1)
	var wave = _source.plunge
	var opening: bool = wave.packet_id(x, t) <= 0
	var scale: float = wave.crest_scale(x,t)
	var next_scale: float = wave.crest_scale(x,t,1)
	# Taller crests turn more sharply in section; borrow rows from flatter water.
	var face_weight := .45 + .38 * maxf(0.0,scale-2.5)
	var next_weight := .25 + .22 * maxf(0.0,next_scale-2.5) * smoothstep(-98.0,-60.0,fronts.y)
	var face_width := 7.0 if opening else clampf(6.0 + scale*1.5, 8.0, 14.0)
	var next_width := clampf(6.5 + next_scale*1.5, 8.0, 14.0)
	var period := maxf(fronts.x-fronts.y, 1.0)
	for i in range(1, arc.size()):
		var z := float(FAR+i)-0.5
		var face := (z-fronts.x-2.0)/face_width
		var next := (z-fronts.y-1.0)/next_width
		var density := 0.50 + face_weight*exp(-face*face) + next_weight*exp(-next*next)
		if z >= -65.0: density += 0.08
		if not opening:
			# The broad face of a giant has a short taper where two packets meet.
			# A crest-only sampler misses this edge even far offshore.
			var edge := absf(fposmod(z-fronts.x,period)-period*0.5)/9.0
			density += .40*exp(-edge*edge)
		else:
			density = 0.13+1.60*exp(-face*face)+.6*exp(-next*next)+(.18 if z>=-65.0 else 0.0)
		arc[i] = arc[i-1]+density
	var j := 1
	for i in range(1, BANK_INTERVALS):
		var target := arc[-1]*i/BANK_INTERVALS
		while arc[j] < target: j += 1
		_zs.append(FAR+j-1+inverse_lerp(arc[j-1],arc[j],target))
	for shore in range(BANK_END, int(SHORE_Z)+1): _zs.append(float(shore))
	# Refine, never overwrite a neighbouring breaker row. Bisecting the
	# intersecting triangles avoids identical z values at lattice crossings.
	for _i in RIDER_ROWS:
		var longest := -1.0
		var ix := 1
		for j2 in range(maxi(1,_zs.bsearch(focus_z-3.8)), mini(_zs.size(),_zs.bsearch(focus_z+3.8)+1)):
			var width := _zs[j2]-_zs[j2-1]
			if width>longest: longest=width; ix=j2
		_zs.insert(ix,(_zs[ix-1]+_zs[ix])*.5)


func _layout(centre: float, fronts := Vector2(INF, INF), x := 0.0, t := 0.0) -> void:
	if fronts.is_finite():
		_train_layout(fronts, x, t, centre)
	else:
		_zs = PackedFloat64Array([centre - 1710.0, centre - 480.0, centre - 160.0, centre - 52.0, centre - 22.0])
		for i in range(-Z_HALF_COUNT, Z_HALF_COUNT + 1):
			_zs.append(centre + i * .5)
		for i in range(1, 10):
			_zs.append(lerpf(centre + Z_HALF_COUNT * .5, SHORE_Z, i / 9.0))
	if whole_sea:
		_add_open_rows()
	_zs.append_array(PackedFloat64Array(SHORE_ROWS))


## Replace the two coarse horizon rows by evenly spaced open-sea rows. The row
## count stays fixed (the index buffer depends on it) as the anchor moves.
func _add_open_rows() -> void:
	var near := PackedFloat64Array()
	var first := 3 if _zs.size() > 4 else 0
	for i in range(first,_zs.size()): near.append(_zs[i])
	var open := PackedFloat64Array([OPEN_FAR-1300.0])
	var count := int((-OPEN_FAR-150.0)/OPEN_ROW)
	var end := minf(near[0]-OPEN_ROW,-150.0)
	for i in count:
		open.append(lerpf(OPEN_FAR,end,float(i)/(count-1)))
	open.append_array(near)
	_zs = open


func _cache_bed(anchor: Vector2, fronts: Vector2, t: float) -> void:
	# A front or rider snap does not change the fixed horizon/shore rows.
	# Retain exact old Bed samples, never interpolate the bottom.
	var same_x := anchor.x == _cache_anchor.x
	var prior_zs := _zs
	var prior := _beds.duplicate() if same_x else PackedFloat64Array()
	if _cache_anchor.y != anchor.y or _cached_fronts != fronts:
		_layout(anchor.y, fronts, anchor.x, t)
	_cached_fronts = fronts
	var nx := _xs.size()
	for ix in nx: _world_xs[ix] = anchor.x + _xs[ix]
	var cursor := 0
	for iz in _zs.size():
		var row := iz * nx
		var z := _zs[iz]
		if same_x:
			while cursor < prior_zs.size() and prior_zs[cursor] < z: cursor += 1
			if cursor < prior_zs.size() and prior_zs[cursor] == z:
				if cursor != iz:
					for ix in nx: _beds[row+ix] = prior[cursor*nx+ix]
				continue
		for ix in nx: _beds[row+ix] = Bed.height(_world_xs[ix], z)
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
		# Three typed scalar writes per vertex instead of individually
		# encoding Godot byte buffers. Static UV/X/COLOR fields stay bit-exact.
		var vertices := part.vertices.to_float32_array()
		var attributes := part.attributes.to_float32_array()
		var vs := part.position_stride >> 2
		var cs := part.attribute_stride >> 2
		var v := (part.position_offset >> 2)+2
		var c := (part.custom_offset >> 2)+2
		for iz in range(part.start_row, part.start_row + part.rows):
			var z := _zs[iz]
			var relative := z - centre
			var zm := z - _zs[iz - 1] if iz > 0 else 0.0
			var zp := _zs[iz + 1] - z if iz + 1 < nz else 0.0
			for _ix in nx:
				vertices[v] = relative
				attributes[c] = zm
				attributes[c+1] = zp
				v += vs
				c += cs
		part.vertices = vertices.to_byte_array()
		part.attributes = attributes.to_byte_array()
		_array_mesh.surface_update_vertex_region(slot, 0, part.vertices)
		_array_mesh.surface_update_attribute_region(slot, 0, part.attributes)
	_array_mesh.custom_aabb = AABB(Vector3(_xs[0], HEIGHT_MIN, _zs[0] - centre),
		Vector3(_xs[-1] - _xs[0], HEIGHT_SPAN, _zs[-1] - _zs[0]))
