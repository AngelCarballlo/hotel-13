extends Node3D
## Static UV grids. Wave geometry lives on the GPU and shares the board's field;
## the render thread receives just time and the board's contact location/velocity.
const SURFACE := preload("res://water/analytic/sea_surface.gdshader")
const LIP := preload("res://water/analytic/sea_lip.gdshader")
const SPRAY := preload("res://water/analytic/crest_spray.gdshader")
const GRAIN := preload("res://water/v2/sea_grain.png")
const FOAM := preload("res://water/analytic/lather.jpg")
const SKY := preload("res://water/analytic/sky_reflection.jpg")
var _materials:Array[ShaderMaterial]=[]
var _mist:ShaderMaterial
var _stamp:=-10.
var _trail:=PackedVector4Array()

func _ready() -> void:
	var surface:=PlaneMesh.new()
	surface.subdivide_width=103
	surface.subdivide_depth=79
	_add("Sea",surface,SURFACE)
	var sheet:=PlaneMesh.new()
	sheet.subdivide_width=95
	sheet.subdivide_depth=14
	# All three neighbouring lips are one instanced draw; their offsets never change.
	var strips:=MultiMesh.new()
	strips.transform_format=MultiMesh.TRANSFORM_3D
	strips.use_custom_data=true
	strips.mesh=sheet
	strips.instance_count=3
	for i:int in 3:
		strips.set_instance_transform(i,Transform3D.IDENTITY)
		strips.set_instance_custom_data(i,Color(i*.5,0.,0.,1.))
	strips.custom_aabb=BOUNDS
	var lips:=MultiMeshInstance3D.new()
	lips.multimesh=strips
	_bind(lips,"Breaking lips",LIP)
	# One small instanced puff per metre of crest; all motion is in the shader.
	var mist_mesh:=MultiMesh.new()
	mist_mesh.transform_format=MultiMesh.TRANSFORM_3D
	mist_mesh.mesh=QuadMesh.new()
	mist_mesh.instance_count=192
	for i:int in mist_mesh.instance_count:
		mist_mesh.set_instance_transform(i,Transform3D.IDENTITY)
	mist_mesh.custom_aabb=BOUNDS
	var mist:=MultiMeshInstance3D.new()
	mist.name="Spindrift"
	mist.multimesh=mist_mesh
	_mist=ShaderMaterial.new()
	_mist.shader=SPRAY
	_mist.set_shader_parameter("lather",FOAM)
	mist.material_override=_mist
	mist.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mist)

const BOUNDS:=AABB(Vector3(-1500,-120,-1300),Vector3(3000,350,2400))
func _add(label:String,grid:PlaneMesh,shader:Shader)->void:
	var node:=MeshInstance3D.new()
	node.mesh=grid
	_bind(node,label,shader)

func _bind(node:GeometryInstance3D,label:String,shader:Shader)->void:
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	mat.set_shader_parameter("capillary",GRAIN)
	mat.set_shader_parameter("skydome",SKY)
	mat.set_shader_parameter("lather",FOAM)
	node.name=label
	node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb=BOUNDS
	add_child(node)
	_materials.append(mat)

func advance(t:float,focus:Vector3,velocity:Vector3,wet:bool=true,rail_load:float=0.)->void:
	var xz:=Vector2(focus.x,focus.z)
	var speed:=Vector2(velocity.x,velocity.z).length()
	var stamp:=t-_stamp>=.19 or t<_stamp
	if stamp:
		var mark:=Vector4(xz.x,xz.y,t,minf(1.,speed*.13) if wet else 0.)
		if _trail.is_empty() or t<_stamp:
			_trail.resize(6)
			_trail.fill(mark)
		else:
			for i in range(5,0,-1): _trail[i]=_trail[i-1]
			_trail[0]=mark
		_stamp=t
	_mist.set_shader_parameter("sea_time",t)
	_mist.set_shader_parameter("focus",xz)
	_mist.set_shader_parameter("board_rail",Vector4(velocity.x,velocity.z,clampf(rail_load,-1.,1.),minf(1.,speed*.13) if wet else 0.))
	for mat in _materials:
		mat.set_shader_parameter("sea_time",t)
		mat.set_shader_parameter("focus",xz)
		mat.set_shader_parameter("wet_speed",minf(1.,speed*.13) if wet else 0.)
		if stamp: mat.set_shader_parameter("wake_marks",_trail)
