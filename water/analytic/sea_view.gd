extends Node3D
## Static UV grids. Wave geometry lives on the GPU and shares the board's field;
## the render thread receives just time and the board's contact location/velocity.
const SURFACE := preload("res://water/analytic/sea_surface.gdshader")
const LIP := preload("res://water/analytic/sea_lip.gdshader")
const SPRAY := preload("res://water/analytic/crest_spray.gdshader")
const GRAIN := preload("res://water/v2/sea_grain.png")
const FOAM := preload("res://water/analytic/lather.jpg")
const SKY := preload("res://water/analytic/sky_reflection.jpg")
var compact := false
var _materials:Array[ShaderMaterial]=[]
var _mist:ShaderMaterial
var _wet_speed := -1.
var _board_rail := Vector4.ZERO
var _stamp:=-10.
var _trail:=PackedVector4Array()
var _sea_mesh: MeshInstance3D
var _lip_mesh: MultiMeshInstance3D
var _spray_mesh: MultiMeshInstance3D
var _bounds_cell := Vector2i.ZERO

func _ready() -> void:
	var surface:=PlaneMesh.new()
	surface.subdivide_width = 103 if compact else 143
	surface.subdivide_depth = 79 if compact else 111
	_sea_mesh = MeshInstance3D.new()
	_sea_mesh.mesh = surface
	_bind(_sea_mesh,"Sea",SURFACE)
	var sheet:=PlaneMesh.new()
	sheet.subdivide_width = 95 if compact else 127
	sheet.subdivide_depth = preload("res://water/v3/wave_field.gd").LIP_SPANS - 1
	# All three neighbouring lips are one instanced draw; their offsets never change.
	var strips:=MultiMesh.new()
	strips.transform_format=MultiMesh.TRANSFORM_3D
	strips.use_custom_data=true
	strips.mesh=sheet
	strips.instance_count=3
	for i:int in 3:
		strips.set_instance_transform(i,Transform3D.IDENTITY)
		strips.set_instance_custom_data(i,Color(i*.5,0.,0.,1.))
	_lip_mesh = MultiMeshInstance3D.new()
	_lip_mesh.multimesh=strips
	_bind(_lip_mesh,"Breaking lips",LIP)
	# One small instanced puff per metre of crest; all motion is in the shader.
	var mist_mesh:=MultiMesh.new()
	mist_mesh.transform_format=MultiMesh.TRANSFORM_3D
	mist_mesh.mesh=QuadMesh.new()
	mist_mesh.instance_count=192
	for i:int in mist_mesh.instance_count:
		mist_mesh.set_instance_transform(i,Transform3D.IDENTITY)
	_spray_mesh = MultiMeshInstance3D.new()
	_spray_mesh.name="Spindrift"
	_spray_mesh.multimesh=mist_mesh
	_mist=ShaderMaterial.new()
	_mist.shader=SPRAY
	_mist.set_shader_parameter("lather",FOAM)
	_spray_mesh.material_override=_mist
	_spray_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_spray_mesh)
	_update_bounds(_bounds_cell)

# The vertex shaders place the sea around focus in world space. A fixed box at
# the origin makes an entire draw vanish when carving along successive reefs.
# Snap the bounds (never the mesh!) so renderer updates are rare. The spray
# spans both the rail under the board and the breaking line near the reef.
const CELL := 128.0
func _update_bounds(cell: Vector2i) -> void:
	_bounds_cell = cell
	var anchor := Vector2(cell) * CELL
	var sea_min := minf(18.0, anchor.y - 1000.0)
	var sea_max := minf(18.0, anchor.y + 1000.0)
	_sea_mesh.custom_aabb = AABB(Vector3(anchor.x - 1000.0, -40.0, sea_min - 1.0), Vector3(2000.0, 100.0, sea_max - sea_min + 2.0))
	_lip_mesh.custom_aabb = AABB(Vector3(anchor.x - 162.0, -40.0, -200.0), Vector3(324.0, 100.0, 400.0))
	var spray_min := minf(-200.0, anchor.y - CELL)
	var spray_max := maxf(200.0, anchor.y + CELL)
	_spray_mesh.custom_aabb = AABB(Vector3(anchor.x - 162.0, -40.0, spray_min), Vector3(324.0, 100.0, spray_max - spray_min))

func _bind(node:GeometryInstance3D,label:String,shader:Shader)->void:
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	mat.set_shader_parameter("capillary",GRAIN)
	mat.set_shader_parameter("skydome",SKY)
	mat.set_shader_parameter("lather",FOAM)
	node.name=label
	node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_materials.append(mat)

func advance(t:float,focus:Vector3,velocity:Vector3,wet:bool=true,rail_load:float=0.,write_frame:bool=true)->void:
	var xz:=Vector2(focus.x,focus.z)
	var cell := Vector2i((xz / CELL).round())
	if cell != _bounds_cell: _update_bounds(cell)
	var speed:=Vector2(velocity.x,velocity.z).length()
	# Keep feedback growing through trimming and pumping, not just paddling speed.
	var wake_energy := minf(1.0, speed / 14.0) if wet else 0.0
	var stamp:=t-_stamp>=.19 or t<_stamp
	if stamp:
		var mark:=Vector4(xz.x,xz.y,t,wake_energy)
		if _trail.is_empty() or t<_stamp:
			_trail.resize(6)
			_trail.fill(mark)
		else:
			for i in range(5,0,-1): _trail[i]=_trail[i-1]
			_trail[0]=mark
		_stamp=t
	if write_frame: set_visual_frame(t, xz)
	# Dry steps do not need a moving rail, nor do the lips consume wake data.
	var rail := Vector4(velocity.x, velocity.z, clampf(rail_load,-1.,1.), wake_energy) if wet else Vector4.ZERO
	if rail != _board_rail:
		_board_rail = rail
		_mist.set_shader_parameter("board_rail", rail)
		_materials[0].set_shader_parameter("board_motion", Vector2(rail.x, rail.y))
	if _wet_speed != wake_energy:
		_wet_speed = wake_energy
		_materials[0].set_shader_parameter("wet_speed", wake_energy)
	if stamp: _materials[0].set_shader_parameter("wake_marks",_trail)

# Only the rendered time and focus are interpolated; wake marks record physics contacts.
func set_visual_frame(t: float, xz: Vector2) -> void:
	_mist.set_shader_parameter("focus",xz)
	_mist.set_shader_parameter("sea_time",t)
	for mat in _materials:
		mat.set_shader_parameter("sea_time",t)
		mat.set_shader_parameter("focus",xz)

func set_light(index: int) -> void:
	var style := Vector2(float(index == 1), float(index == 2))
	_mist.set_shader_parameter("light_style", style)
	for mat in _materials:
		mat.set_shader_parameter("light_style", style)

func reset_trail() -> void:
	_stamp = -10.
	_trail.clear()
	_set_impact(Vector4(0., 0., -10., 0.))

func splash_at(point: Vector3, time: float, impulse: float) -> void:
	_set_impact(Vector4(point.x, point.z, time, smoothstep(1., 12., impulse)))

func _set_impact(mark: Vector4) -> void:
	_mist.set_shader_parameter("entry_mark", mark)
	_materials[0].set_shader_parameter("entry_mark", mark)
