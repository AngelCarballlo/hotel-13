extends SceneTree
# The derivative optical texture must bind to all three materials while the
# ocean's real sky is shared, not copied/converted to a second visual sky.
const SEA := preload("res://water/ocean_surface.gd")
const W := preload("res://ocean/wave_field.gd")
const SKY := preload("res://coast/assets/horizon.jpg")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var sea := SEA.new()
	root.add_child(sea)
	sea.set_field(W)
	sea.apply_time(1.1)
	var failures := 0
	var grid: MeshInstance3D = sea.get_node("OceanGrid")
	var for_review: Array[Material] = [grid.mesh.surface_get_material(0), grid.mesh.surface_get_material(1),sea.water_material()]
	for m in for_review:
		var tint = m.get_shader_parameter("sky_panorama")
		var ripple: Texture2D = m.get_shader_parameter("pattern_tex")
		if tint != SKY:
			printerr("FAIL water optics: material does not reflect the level's sky")
			failures += 1
		if ripple == null or ripple.get_width() != 512 or ripple.get_height() != 512 or not ripple.get_image().has_mipmaps():
			printerr("FAIL water optics: missing mipmapped normal/whitewater atlas")
			failures += 1
	sea.free()
	if failures == 0:
		print("PASS water optics: field, shoal and curling wall share a mipped normal/whitewater atlas and the actual sky resource")
	quit(1 if failures>0 else 0)
