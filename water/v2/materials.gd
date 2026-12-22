extends RefCounted
## Shared optical material for CPU water and the independently meshed lip.
const SHADERS := {
	&"surface": preload("res://water/v2/surface.gdshader"),
	&"shore": preload("res://water/v2/shore.gdshader"),
	&"lip": preload("res://water/v2/lip.gdshader"),
}
const LINEA := {
	&"surface": preload("res://water/v2/linea_surface.gdshader"),
	&"shore": preload("res://water/v2/linea_shore.gdshader"),
	&"lip": preload("res://water/v2/linea_lip.gdshader"),
}
const GRAIN := "res://water/v2/sea_grain.png"
const SKY := "res://coast/assets/horizon.jpg" # same resource as the visible sky
const IOR := 1.333
const ABSORPTION := Vector3(.55, .21, .115)

static func create(kind: StringName, linea := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = LINEA[kind] if linea else SHADERS[kind]
	if not linea:
		mat.set_shader_parameter("grain_atlas", load(GRAIN))
		mat.set_shader_parameter("coast_sky", load(SKY))
	mat.set_shader_parameter("vertex_hydro", true)
	mat.set_shader_parameter("fresnel_ior", IOR)
	mat.set_shader_parameter("absorption_rgb", ABSORPTION)
	return mat
