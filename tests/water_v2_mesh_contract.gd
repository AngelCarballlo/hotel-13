extends SceneTree

func _initialize() -> void:
	if not ResourceLoader.exists("res://water/v2/materials.gd"):
		printerr("FAIL water v2 mesh: CPU material factory missing")
		quit(1)
		return
	var factory: Script = load("res://water/v2/materials.gd")
	var surface: ShaderMaterial = factory.create(&"surface")
	var shore: ShaderMaterial = factory.create(&"shore")
	var lip: ShaderMaterial = factory.create(&"lip")
	var valid := surface.shader != shore.shader and surface.shader != lip.shader and shore.shader != lip.shader
	for mat in [surface, shore, lip]:
		var names: Array = mat.shader.get_shader_uniform_list().map(func(p): return p.name)
		valid = valid and not names.has("height_frames") and not names.has("roof_columns")
		if mat == lip:
			valid = valid and not names.has("hydro_map")
		else:
			valid = valid and names.has("hydro_map") and names.has("hydro_texel") and names.has("mapped_hydro")
		valid = valid and (mat.get_shader_parameter("grain_atlas") as Texture2D).get_width() == 256
		valid = valid and mat.get_shader_parameter("vertex_hydro") == true
		mat.set_shader_parameter("ocean_time", 14.1)
		valid = valid and absf(mat.get_shader_parameter("ocean_time") - 14.1) < .001
	print("PASS water mesh passes consume CPU or RGBA8 lattice data; lip independent of lattice" if valid else "FAIL water mesh contract: RGBA8 data path missing")
	quit(0 if valid else 1)
