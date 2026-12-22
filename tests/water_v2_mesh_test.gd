extends SceneTree
# Confirm there is only one shader displacement and the texture matches real
# water in the same epoch. No optional WebGL render texture formats.
const PATH := "res://water/v2/surface_mesh.gd"
const State := preload("res://water/v2/coastal_state.gd")
const Plunge := preload("res://water/v2/plunging_wave.gd")
const TEST_SHADER := """
shader_type spatial;
render_mode unshaded;
uniform bool mapped_hydro;
uniform sampler2D hydro_map : repeat_disable, filter_nearest;
uniform vec2 hydro_texel;
uniform vec2 hydro_height_range;
varying float depth;
void vertex() {
	vec4 p=textureLod(hydro_map,UV,0.);
	if(mapped_hydro) VERTEX.y = (dot(p.rg,vec2(65280.,255.))/65535.)*hydro_height_range.y+hydro_height_range.x;
	depth = dot(p.ba,vec2(65280.,255.))/65535.*96.;
}
void fragment() {
	if(depth<.008) discard;
	ALBEDO=vec3(min(1.,depth*.35),.23+hydro_texel.x,.54);
}
"""
var _errors := 0


class FaceProbe extends RefCounted:
	var state := State.new()
	var count := 0
	var poisoned := false
	var extreme := false
	var tick: int:
		get: return state.tick

	func face_at(x: float, z: float) -> Vector4:
		return state.face_at(x, z)

	func render_row(xs: PackedFloat64Array, z: float, beds: PackedFloat64Array, offset: int) -> PackedVector2Array:
		count += xs.size()
		var row := state.render_row(xs, z, beds, offset)
		if extreme:
			for j in xs.size(): row[j] = Vector2(29.875 if xs[j] > 0.0 else -21.125, 45.0)
		if poisoned and z > 0.0:
			row[-1] = Vector2(NAN, 1.0)
		return row


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		_errors += 1
		printerr("FAIL: ", message)


func _run() -> void:
	if not ResourceLoader.exists(PATH):
		printerr("FAIL: no committed-epoch depth map and mesh at ", PATH)
		quit(1)
		return
	var surface_script: Script = load(PATH)
	var source := FaceProbe.new()
	_check(source.state.reset(), "prepare real coastal state")
	for i in 1180:
		if not source.state.step():
			_check(false, "real coast field rejected ordinary fixture tick " + str(i))
			quit(1)
			return

	_test_reused_row(source.state)
	var body = surface_script.new()
	root.add_child(body)
	var shader := Shader.new()
	shader.code = TEST_SHADER
	var deep := ShaderMaterial.new()
	deep.shader = shader
	var shore := ShaderMaterial.new()
	shore.shader = shader
	_check(body.configure(source, deep, shore), "bind deep and shore materials and real state")
	_check(not body.sync(source.tick + 1, Vector2(0.0, -26.0)), "reject samples with a different physical epoch")
	_check(body.sync(source.tick, Vector2(0.0, -26.0)), "publish source epoch without recomputing another wave")
	if not body.has_method("field_epoch"):
		printerr("FAIL: mesh lacks a committed-epoch watermark")
		body.free()
		quit(1)
		return
	_check(body.field_epoch() == source.tick, "surface epoch matches the underlying hydraulic epoch")
	var engine_mesh: ArrayMesh = body.mesh
	_check(engine_mesh.get_surface_count() == 2, "shore fragments sort separately from the opaque sea")
	_check(engine_mesh.surface_get_material(0) == deep and engine_mesh.surface_get_material(1) == shore,
		"use agreed material in the matching segment")

	var texture: ImageTexture = deep.get_shader_parameter("hydro_map")
	_check(texture != null and texture == shore.get_shader_parameter("hydro_map"),
		"both materials read one texture")
	if texture == null:
		body.free()
		quit(1)
		return
	var initial0 := _geometry(body, 0)
	var initial1 := _geometry(body, 1)
	var expected_columns := texture.get_width()
	var n0: int = initial0[Mesh.ARRAY_VERTEX].size()
	var n1: int = initial1[Mesh.ARRAY_VERTEX].size()
	_check(expected_columns == 31 and n0 + n1 < 2250 and source.count == n0 + n1 - expected_columns,
		"bounded grid budget and no resampling of the shared seam")
	_check(deep.get_shader_parameter("mapped_hydro") and shore.get_shader_parameter("mapped_hydro"),
		"both materials displace only from the packed hydraulic texture")
	var initial_reads := source.count
	_check(body.sync(source.tick, Vector2(0.13, -26.2)) and source.count == initial_reads,
		"skip duplicate calls at one physical epoch and anchor")
	var image: Image = body.get("_image")
	_check(image.get_format() == Image.FORMAT_RGBA8 and not image.has_mipmaps(), "only ordinary uncompressed color bytes")
	var result0 := _verify_surface(body, source, image, initial0)
	var result1 := _verify_surface(body, source, image, initial1)
	_check(maxf(result0.x, result1.x) < 0.00065 and maxf(result0.y, result1.y) < 0.00074,
		"GPU samples represent the same wet data as the CPU within encoding precision")
	_check(result0.z > 500 and result1.w > 40, "dry land remains classified dry using the actual bed")
	var seam := true
	for i in expected_columns:
		var j := n0 - expected_columns + i
		seam = seam and initial0[Mesh.ARRAY_VERTEX][j] == initial1[Mesh.ARRAY_VERTEX][i]
		seam = seam and initial0[Mesh.ARRAY_TEX_UV][j] == initial1[Mesh.ARRAY_TEX_UV][i]
	_check(seam, "deep/shore share position and exact texel, so no overlap or mixed phase at the shore line")
	_check(result0.x < 1 and result1.x < 1, "raw bases remain y=0; height does not apply twice")
	var clean_epoch: int = body.field_epoch()
	var clean_bytes := image.get_data()
	var clean_position: Vector3 = body.global_position
	source.poisoned = true
	_check(source.state.step(), "advance source for rejected atlas")
	_check(not body.sync(source.tick, Vector2(6.0, -30.0)), "reject even late invalid atlas values")
	_check(body.field_epoch() == clean_epoch and image.get_data() == clean_bytes and body.global_position == clean_position,
		"failed atlas leaves previously published bytes, geometry and epoch untouched")
	source.poisoned = false
	var ds: PackedInt32Array = initial0[Mesh.ARRAY_INDEX]
	var s1: PackedInt32Array = initial1[Mesh.ARRAY_INDEX]
	for i in 14:
		if not source.state.step():
			_check(false, "real coast advanced through later test epoch")
			break
	_check(body.sync(source.tick, Vector2(7.5, -40.0)), "recenter around board")
	var moved0 := _geometry(body, 0)
	var moved1 := _geometry(body, 1)
	_check(body.mesh == engine_mesh and moved0[Mesh.ARRAY_INDEX] == ds and moved1[Mesh.ARRAY_INDEX] == s1,
		"reuse mesh identity and static indexed topology across epochs and recentering")
	var world_shore: Vector3 = body.to_global(moved1[Mesh.ARRAY_VERTEX][expected_columns / 2])
	_check(absf(world_shore.z + 6.0) < 0.00001 and absf(world_shore.x - 6.0) < 0.00001,
		"shore boundary stays on coast after changing both anchor axes")
	var new_result := _verify_surface(body, source, body.get("_image"), moved0)
	_check(new_result.x < 0.00065 and new_result.y < 0.00074 and body.field_epoch() == source.tick,
		"recentred texels track the real moving wave in world space")
	# Use both real GPU decode endpoints; an oversized synthetic swell must not
	# saturate at the legacy +16m ceiling or disappear during frustum culling.
	var limits: Variant = deep.get_shader_parameter("hydro_height_range")
	_check(limits is Vector2 and limits == shore.get_shader_parameter("hydro_height_range"), "both shaders use the same height decode")
	source.extreme = true
	_check(source.state.step() and body.sync(source.tick, Vector2(7.5,-40.0)), "publish a giant independently of the procedural opening set")
	if limits is Vector2:
		var encoded: Image = body.get("_image")
		for side in [0, encoded.get_width()-1]:
			var px := encoded.get_pixel(side, 0)
			var value: float = limits.x + (px.r*65280.0+px.g*255.0)/65535.0*limits.y
			_check(absf(value - (-21.125 if side == 0 else 29.875)) < .001, "giant crest and deep trough survive the actual atlas encode/decode")
			_check(body.mesh.custom_aabb.position.y <= value and value <= body.mesh.custom_aabb.end.y, "displaced vertex stays inside engine culling bounds")
	source.extreme = false
	var perf := PackedFloat64Array()
	for i in 60:
		if not source.state.step() or not source.state.step():
			_check(false, "advancing performance fixture rejected")
			break
		var t := Time.get_ticks_usec()
		var ok: bool = body.sync(source.tick, Vector2(6.0, -32.0))
		perf.append(float(Time.get_ticks_usec() - t) / 1000.0)
		if not ok:
			_check(false, "performance sample failed to render")
			break
	perf.sort()
	if not perf.is_empty():
		print("Mesh SURFACE: ", n0 + n1, " vertices; texture ", texture.get_width(), "x", texture.get_height(),
			"; max y error ", maxf(result0.x, result1.x), "/", new_result.x,
			" m, depth error ", maxf(result0.y, result1.y), " m; sync median ",
			perf[perf.size() / 2], " ms and p95 ", perf[ceili(.95 * perf.size()) - 1], " ms (renderer fixture)")
	print("MESH V2: ", _errors, " errors")
	body.free()
	quit(1 if _errors else 0)


func _test_reused_row(state: RefCounted) -> void:
	if not state.has_method("render_row_into"):
		_check(false, "coastal atlas can render into reusable caller storage")
		return
	var xs := PackedFloat64Array([-25.0, -6.0, 0.0, 8.0, 23.0])
	var beds := PackedFloat64Array()
	var output := PackedVector2Array()
	output.resize(xs.size())
	for shaped in [false, true]:
		state.plunge = Plunge.new() if shaped else null
		for z in [-100.0, -23.6, -6.0, 15.0]:
			_check(state.render_row_into(xs, z, beds, 0, output), "same row buffer reused")
			for i in xs.size():
				var physical: Vector4 = state.face_at(xs[i], z)
				_check(output[i].distance_to(Vector2(physical.x, physical.z)) < 0.00001,
					"reused buffer matches the physical row offshore, in the breaker and on land")
	state.plunge = null
	_check(not state.render_row_into(xs, -23.6, beds, 0, PackedVector2Array()),
		"wrong-size caller storage rejected without allocation")


func _verify_surface(body: MeshInstance3D, source: RefCounted, image: Image, arrays: Array) -> Vector4:
	var pos: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var loss := Vector4.ZERO
	for i in pos.size():
		var p := body.to_global(pos[i])
		if absf(p.y) > 0.000001: # a deformed base would double the shader offset
			loss.x = INF
		var actual: Vector4 = source.face_at(p.x, p.z)
		var data := image.get_pixel(int(uv[i].x * image.get_width()), int(uv[i].y * image.get_height()))
		var decoded_y: float = (data.r * 65280.0 + data.g * 255.0) * body.HEIGHT_SPAN / 65535.0 + body.HEIGHT_MIN
		var decoded_depth := (data.b * 65280.0 + data.a * 255.0) * 96.0 / 65535.0
		loss.x = maxf(loss.x, absf(decoded_y - actual.x))
		loss.y = maxf(loss.y, absf(decoded_depth - minf(96.0, actual.z)))
		loss.z += float(decoded_depth >= 0.008)
		loss.w += float(decoded_depth == 0.0 and actual.z == 0.0)
	return loss


func _geometry(body: MeshInstance3D, slot: int) -> Array:
	var result := body.mesh.surface_get_arrays(slot)
	if DisplayServer.get_name() != "headless":
		return result
	# Headless dummy does not emulate sub-buffer writes. Decode exactly the
	# staged position bytes sent to it and exercise the draws in the Web fixture.
	var part: RefCounted = body.get("_parts")[slot]
	var vertices: PackedVector3Array = result[Mesh.ARRAY_VERTEX]
	var v: PackedByteArray = part.vertices
	var a: PackedByteArray = part.attributes
	var texels: PackedVector2Array = result[Mesh.ARRAY_TEX_UV]
	for i in vertices.size():
		var vi: int = i * part.position_stride + part.position_offset
		vertices[i] = Vector3(v.decode_float(vi), v.decode_float(vi + 4), v.decode_float(vi + 8))
		var ui: int = i * part.attribute_stride + part.uv_offset
		texels[i] = Vector2(a.decode_float(ui), a.decode_float(ui + 4))
	result[Mesh.ARRAY_VERTEX] = vertices
	result[Mesh.ARRAY_TEX_UV] = texels
	return result
