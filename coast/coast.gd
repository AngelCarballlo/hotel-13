extends Node3D
## Playa de la Aguja. The same height function builds the visible strip and grounds the walker.

const STRAND := preload("res://coast/assets/strand.glb")
const SKY_TEXTURE := "res://coast/assets/horizon.jpg"
const SAND_TEXTURE := preload("res://coast/assets/grain.png")
const SKY_SHADER := preload("res://coast/sky.gdshader")
const SAND_SHADER := preload("res://coast/sand.gdshader")
const FOLIAGE_SHADER := preload("res://coast/foliage.gdshader")
const PRINT_SHADER := preload("res://coast/footprint.gdshader")
const SUN_VECTOR := Vector3(-0.47, 0.24, -0.85)
var linea := false
var _leaves: ShaderMaterial
var _sand_plane: MeshInstance3D
var _sand_pigment: ShaderMaterial
var _inland_shift:=0.0
var _tracks:MultiMesh
var _track_mat:ShaderMaterial
var _track_clock:=0.
var _track_index:=0
var _track_distance:=0.
var _tracked:=false
var _previous:=Vector3.ZERO
var _birds: Array[Node3D] = []
var _wings: Array[Node3D] = []

func _ready() -> void:
	name = "Coast"
	_light()
	_sand()
	_landmarks()
	_footprints()
	_bird_flock()

## Optionally attach the water system's bathymetry before entering the tree.
var _bed_sampler: Callable

func set_bed_sampler(sampler: Callable) -> void:
	assert(not is_inside_tree(), "Set the bed before building the coast")
	_bed_sampler = sampler

func sample_ground(x: float, z: float) -> float:
	if _bed_sampler.is_valid():
		return float(_bed_sampler.call(x, z))
	if z < 0.0:
		return z * 0.29
	var toe := smoothstep(28.0, 49.0, z)
	return z * 0.07 + toe * (1.9 + 1.30*cos(.057*x+.032*z) + .80*sin(.045*x-.075*z) + .45*cos(.132*x-.052*z))

func _light() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	var panorama: Texture2D = load("res://coast/linea/atlantic.jpg" if linea else SKY_TEXTURE)
	sky_mat.set_shader_parameter("horizon", panorama)
	sky_mat.set_shader_parameter("vertical_scale", .5*panorama.get_width()/panorama.get_height())
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_256 if linea else Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#e1edff") if linea else Color("#d6e5e3")
	env.ambient_light_energy = 0.93 if linea else 0.67
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color("#dfd9c2")
	env.fog_density = 0.0011
	env.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.name = "TradeWindSky"
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = "LateSun"
	sun.light_color = Color("#ffe8cd") if linea else Color("#ffe4bb")
	sun.light_energy = 1.08
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	# Fit the atlas to the near rider instead of blurring both feet together.
	var compact_shadows := int(ProjectSettings.get_setting_with_override("rendering/lights_and_shadows/directional_shadow/size")) <= 1024
	sun.directional_shadow_max_distance = 25.0 if compact_shadows else 39.0
	sun.shadow_blur = .65 if compact_shadows else 1.0
	sun.shadow_bias = 0.055
	sun.shadow_normal_bias = .70 if compact_shadows else 1.0
	add_child(sun)
	sun.look_at_from_position(SUN_VECTOR.normalized()*12.,Vector3.ZERO,Vector3.UP)

	if linea:
		sun.look_at_from_position(Vector3(-.257,.285,-.953).normalized()*12.,Vector3.ZERO,Vector3.UP)

# The sky, sky reflection, mist and physical lights use the same palette.
# Changing the sky re-bakes radiance only when switching a preset.
func set_light(index: int) -> void:
	if not linea: return
	var env: Environment = get_node("TradeWindSky").environment
	var sun := get_node("LateSun") as DirectionalLight3D
	var mat := env.sky.sky_material as ShaderMaterial
	mat.set_shader_parameter("light_style", Vector2(float(index == 1), float(index == 2)))
	sun.light_color = [Color("ffe8cd"), Color("ffbe83"), Color("c2d6ff")][index]
	sun.light_energy = [1.05, 1.14, .72][index]
	env.ambient_light_color = [Color("e1edff"), Color("f5d7ca"), Color("9abbea")][index]
	env.ambient_light_energy = [.85, .79, .75][index]
	env.fog_light_color = [Color("dfd9c2"), Color("ffcc9e"), Color("98b0d0")][index]

func clear_tracks() -> void:
	_track_index = 0
	_tracks.visible_instance_count = 0
	_tracked = false
	_track_distance = 0.

func _sand() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://coast/linea/sand.gdshader") if linea else SAND_SHADER
	if linea:
		mat.set_shader_parameter("drift",preload("res://coast/linea/drifts.svg"))
		mat.set_shader_parameter("sand_grain", SAND_TEXTURE)
	else:
		mat.set_shader_parameter("grain_map",SAND_TEXTURE)
	# Exact z=0 vertices keep the sloping seabed from swallowing the waterline.
	var rows := PackedFloat32Array([-210., -70.])
	if _bed_sampler.is_valid():
		# Resolve the nearshore bank rather than drawing a plane over its crest.
		for i in range(-68, 0, 2):
			rows.append(float(i))
	else:
		rows.append_array(PackedFloat32Array([-23.,-10.,-4.]))
	rows.append_array(PackedFloat32Array([0.,4.,12.,22.,28.]))
	for i in range(32,153,4):
		rows.append(float(i))
	rows.append_array(PackedFloat32Array([176.,208.,256.,320.]))
	var cols := 104
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var indices := PackedInt32Array()
	var stride := cols + 1
	var total := stride * rows.size()
	verts.resize(total)
	normals.resize(total)
	tangents.resize(total * 4)
	indices.resize(cols * (rows.size()-1) * 6)
	var spacing := 624.0 / cols
	for row in rows.size():
		var z := rows[row]
		for col in stride:
			var x := lerpf(-312.,312.,float(col)/cols)
			var a := row*stride+col
			verts[a] = Vector3(x,sample_ground(x,z),z)
			tangents[a*4] = 1.
			tangents[a*4+3] = 1.
			if col<cols and row<rows.size()-1:
				var k := (row*cols+col)*6
				indices[k] = a
				indices[k+1] = a+1
				indices[k+2] = a+stride
				indices[k+3] = a+1
				indices[k+4] = a+stride+1
				indices[k+5] = a+stride
	# Differentiate the baked mesh rather than resampling the bed four more
	# times per vertex. Weight the slopes, since offshore rows are farther apart.
	for row in rows.size():
		var prev := maxi(0,row-1)
		var next := mini(rows.size()-1,row+1)
		var back := rows[row]-rows[prev]
		var fore := rows[next]-rows[row]
		for col in stride:
			var a := row*stride+col
			var left := maxi(0,col-1)
			var right := mini(cols,col+1)
			var dx := (verts[row*stride+right].y-verts[row*stride+left].y)/(spacing*(right-left))
			var dz := (verts[next*stride+col].y-verts[prev*stride+col].y)/(back+fore)
			if back>0. and fore>0.:
				var incoming := (verts[a].y-verts[prev*stride+col].y)/back
				var outgoing := (verts[next*stride+col].y-verts[a].y)/fore
				dz = (fore*incoming+back*outgoing)/(back+fore)
			normals[a] = Vector3(-dx,1.,-dz).normalized()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_INDEX] = indices
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var sand := MeshInstance3D.new()
	sand.name="SandAndSeabed"
	sand.mesh=m
	sand.material_override=mat
	_sand_plane=sand
	_sand_pigment=mat
	sand.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sand)

func _landmarks() -> void:
	var art := STRAND.instantiate()
	add_child(art)
	var stone := StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo = true
	stone.roughness=.91
	_leaves=ShaderMaterial.new()
	_leaves.shader=FOLIAGE_SHADER
	for item in art.find_children("*","MeshInstance3D",true,false):
		var mi := item as MeshInstance3D
		mi.material_override = _leaves if mi.name.begins_with("Windfield") else stone

func _footprints() -> void:
	var plane:=PlaneMesh.new()
	plane.size=Vector2(.205,.324)
	_track_mat=ShaderMaterial.new()
	_track_mat.shader=PRINT_SHADER
	_tracks=MultiMesh.new()
	_tracks.transform_format=MultiMesh.TRANSFORM_3D
	_tracks.use_custom_data=true
	_tracks.mesh=plane
	_tracks.instance_count=28
	_tracks.visible_instance_count=0
	var ni:=MultiMeshInstance3D.new()
	ni.name="Footprints"
	ni.multimesh=_tracks
	ni.material_override=_track_mat
	ni.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ni)

## Keep the visible patch under long walks/rides. The core's shoreline row never moves.
## Longitude jumps by a multiple of the six-metre grid; inland rows stretch only
## behind the player. No per-frame mesh rebuilding, terrain allocation or new colliders.
func _cover_sand(pos:Vector3) -> void:
	if _sand_plane==null: return
	var next_x:=_sand_plane.position.x
	var next_z:=_inland_shift
	if absf(pos.x-next_x)>180.:
		next_x=roundf(pos.x/120.)*120.
	if pos.z>next_z+116. or (next_z>0. and pos.z<next_z+51.):
		next_z=maxf(0.,floorf((pos.z-66.)/48.)*48.)
	if next_x==_sand_plane.position.x and next_z==_inland_shift: return
	_inland_shift=next_z
	_sand_plane.position.x=next_x
	_sand_pigment.set_shader_parameter("inland_shift",next_z)
	# Shader-displaced geometry needs an explicit CPU-side culling bound.
	_sand_plane.custom_aabb=AABB(Vector3(-312.,-63.,-210.),Vector3(624.,99.+.07*next_z,530.+next_z))

## Real travelled distance, not time or input: a blocked or stationary rider leaves no track.
func track_rider(pos:Vector3, vel:Vector3, state:StringName) -> void:
	_cover_sand(pos)
	if _tracks==null: return
	if state!=&"walk" or pos.z<.34:
		_tracked=false
		_track_distance=0.
		return
	var travel:=Vector2(pos.x-_previous.x,pos.z-_previous.z).length()
	_previous=pos
	if not _tracked or travel>1.8:
		_tracked=true
		_track_distance=0.
		return
	if vel.length_squared()<.25: return
	_track_distance+=travel
	if _track_distance<.82: return
	_track_distance=fmod(_track_distance,.82)
	var f:=Vector3(vel.x,0.,vel.z).normalized()
	var dx:=(sample_ground(pos.x+.15,pos.z)-sample_ground(pos.x-.15,pos.z))/.30
	var dz:=(sample_ground(pos.x,pos.z+.15)-sample_ground(pos.x,pos.z-.15))/.30
	var normal:=Vector3(-dx,1.,-dz).normalized()
	f=f.slide(normal).normalized()
	var right:=f.cross(normal).normalized()
	var side:=1. if _track_index%2==0 else -1.
	var anchor:=pos+right*side*.108-f*.12
	anchor.y=sample_ground(anchor.x,anchor.z)+.009
	var i:=_track_index%_tracks.instance_count
	_tracks.set_instance_transform(i,Transform3D(Basis(right,normal,-f),anchor))
	var darkness:=lerpf(1.,.50,smoothstep(2.6,6.2,pos.z))
	_tracks.set_instance_custom_data(i,Color(_track_clock,1. if side>0. else 0.,darkness,1.))
	_track_index+=1
	_tracks.visible_instance_count=mini(_track_index,_tracks.instance_count)

func _bird_flock() -> void:
	# Two folded planes per wing keep a recognisable small gull silhouette, not painted sky specks.
	var m := StandardMaterial3D.new()
	m.albedo_color=Color("#708586")
	m.roughness=.95
	m.cull_mode=BaseMaterial3D.CULL_DISABLED
	for i in 4:
		var bird := Node3D.new()
		bird.name="Shearwater%d"%i
		add_child(bird)
		_birds.append(bird)
		for sg in [-1.,1.]:
			var wing := MeshInstance3D.new()
			var st:=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var s:=float(sg)
			var a:=Vector3(0.,0.,-.16)
			var b:=Vector3(0.,0.,.20)
			var c:=Vector3(.32*s,.14,.01)
			var d:=Vector3(.42*s,.12,.17)
			var e:=Vector3(.76*s,.035,.23)
			for q in [a,c,b,b,c,d,c,e,d]:
				st.add_vertex(q)
			st.generate_normals()
			wing.mesh=st.commit()
			wing.material_override=m
			wing.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bird.add_child(wing)
			_wings.append(wing)
	apply_time(0.)

func apply_time(t: float) -> void:
	_track_clock=t
	if linea and _sand_pigment: _sand_pigment.set_shader_parameter("tide_time", t)
	if _track_mat: _track_mat.set_shader_parameter("wind_time",t)
	if _leaves: _leaves.set_shader_parameter("wind_time",t)
	for i in _birds.size():
		var phi:=t*.051+float(i)*.27
		var b:=_birds[i]
		var offset:=Vector3(-28.,9.2,-59.) if i<2 else Vector3(55.,11.,-87.)
		b.position=offset+Vector3(sin(phi)*15.+i*1.15, sin(t*.23+i)*.37+i*.54,cos(phi)*7.+i*2.3)
		b.rotation.y=-atan2(cos(phi)*15.,-sin(phi)*7.)
		b.rotation.z=.12*sin(phi*.6)
		var flap:=pow(maxf(0.,sin(t*.72+i*3.1)),5.)*.41*sin(t*7.8+i*1.8)
		_wings[i*2].rotation.z=-flap
		_wings[i*2+1].rotation.z=flap
