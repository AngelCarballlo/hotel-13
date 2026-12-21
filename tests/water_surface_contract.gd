extends SceneTree
# CPU source + visual lattice contract, without requiring a graphics device.
# A moving affine surface makes both the temporal blend and both axes exact.
class ReferenceField:
	static func sample_height(x: float, z: float, t: float) -> float:
		return 0.04*x + 0.12*z + 0.7*t
	static func crest_z(_x: float, t: float) -> float:
		return -28.0 + fmod(t*1.6, 8.0)
	static func breaker_strength(_x: float, _t: float) -> float:
		return 0.8

var errors := 0

func expect(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL water: ", message)
		errors += 1

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	if not ResourceLoader.exists("res://water/ocean_surface.gd"):
		printerr("FAIL water: missing the wave-field-driven sea surface")
		quit(1)
		return
	var surface = load("res://water/ocean_surface.gd").new()
	root.add_child(surface)
	surface.set_field(ReferenceField)
	surface.set_rider(Vector3(0,0,-28), 5.0, true)
	for t in [0.0, 0.039, 3.14, 3.14, 0.2]:
		surface.apply_time(t)
		# Use the exact CPU data uploaded for each vertex and the GPU's actual blend.
		var sea: MeshInstance3D = surface.get_node("OceanGrid")
		var mat: ShaderMaterial = sea.mesh.surface_get_material(0)
		var blend: float = mat.get_shader_parameter("frame_blend")
		var arrays := sea.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var image: Image = surface._height_image
		var checked := 0
		for i in range(0, points.size(), 11):
			var p := points[i] + sea.position
			if absf(p.x) > 10 or p.z < -40 or p.z > -17:
				continue
			var c := image.get_pixel(int(uv[i].x*image.get_width()),int(uv[i].y*image.get_height()))
			expect(absf(lerpf(c.r,c.g,blend)-ReferenceField.sample_height(p.x,p.z,t))<0.003,
					"lattice/physics/time disagreement")
			checked += 1
		expect(checked >= 6, "not enough resolution in the line-up")
		expect(points.size() < 8500, "near and far grids should share a bounded budget")
	var lip: Material = surface.water_material()
	expect(lip is ShaderMaterial and not lip.get_shader_parameter("sample_grid"), "lip must not sample/displace a second time")
	expect(surface.get_node("OceanGrid").mesh.get_surface_count()==2, "deep opaque water and genuinely translucent shoal")
	surface.set_rider(Vector3(116,0,-92), 8.0, true)
	surface.apply_time(3.14)
	expect(absf(surface.get_node("OceanGrid").position.x - 116.0)<8.1, "grid did not follow rider offshore")
	surface.set_rider(Vector3(116,0,-92), 0.0, false)
	if surface.has_method("notify_impact"):
		surface.notify_impact(Vector3(117,1,-93),6.0)
		var pulse: Vector4 = lip.get_shader_parameter("impact_stamp")
		expect(pulse.w > 0.6 and absf(pulse.x-117.0) < .001, "landing foam missing at real impact")
		surface.set_rider(Vector3(117.2,0,-94),5,true)
		surface.apply_time(3.24)
		expect(surface.get_node("SprayPort").emitting, "moving rail produces no droplets")
		surface.set_rider(Vector3(117.2,0,-94),0,false)
		surface.apply_time(3.34)
		expect(not surface.get_node("SprayPort").emitting, "spray must stop ashore")
	else:
		expect(false, "landing splash is missing")
	surface.free()
	if errors == 0:
		print("PASS water: CPU/GPU height endpoints, clock interpolation, pause/seek, bounded grid, real shoal, nondisplaced lip, reanchor")
	quit(0 if errors == 0 else 1)
