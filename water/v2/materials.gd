extends RefCounted
## Shared optical material for CPU water and the independently meshed lip.
const SHADERS := {
	&"surface": preload("res://water/v2/surface.gdshader"),
	&"shore": preload("res://water/v2/shore.gdshader"),
	&"lip": preload("res://water/v2/lip.gdshader"),
}
const GRAIN := preload("res://water/v2/sea_grain.png")
const SKY := preload("res://coast/assets/horizon.jpg") # same resource as the visible sky
const IOR := 1.333
const ABSORPTION := Vector3(.55, .21, .115)

static func create(kind: StringName) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADERS[kind]
	mat.set_shader_parameter("grain_atlas", GRAIN)
	mat.set_shader_parameter("coast_sky", SKY)
	mat.set_shader_parameter("vertex_hydro", true)
	mat.set_shader_parameter("fresnel_ior", IOR)
	mat.set_shader_parameter("absorption_rgb", ABSORPTION)
	return mat
