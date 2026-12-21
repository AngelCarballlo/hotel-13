extends Node3D
## A finite, thick, re-entrant curtain. No shader displacement or heightfield collision can flatten its hollow.
## Rider, buoyancy and this mesh all read WaveField and the owner's single fixed simulation time.

const Field := preload("res://ocean/wave_field.gd")
const Spray := preload("res://ocean/crest_spray.gd")
const MIN_AGE := Field.SPENT_START_X
const MAX_AGE := 31.0

@export_enum("Low", "Balanced", "High") var detail: int = 1
var _focus_given := false
var _focus := 0.0
var _material: Material
var _pieces: Array[Ribbon] = []
var _last_time := -INF
var _mist: MultiMeshInstance3D

class Ribbon:
	var node: MeshInstance3D
	var mesh := ArrayMesh.new()
	var cols: int
	var steps: int
	var base: PackedVector3Array
	var v: PackedVector3Array
	var n: PackedVector3Array
	var colors: PackedColorArray
	var uv: PackedVector2Array
	var idx: PackedInt32Array
	var thick: PackedFloat32Array
	var lap: PackedFloat32Array
	var authored_foam: PackedFloat32Array
	var last := -INF
	var last_focus := -INF
	var last_state := Vector2(-1,-1)

func _ready() -> void:
	_prepare()

func set_focus_x(world_x: float) -> void:
	_focus=world_x
	_focus_given=true

func set_water_material(material: Material) -> void:
	_material=material
	for r in _pieces:
		r.node.material_override=material

func _prepare() -> void:
	if not _pieces.is_empty():
		return
	if _material==null:
		var fallback := StandardMaterial3D.new()
		fallback.albedo_color=Color(0.055,0.41,0.43)
		fallback.roughness=0.28
		fallback.cull_mode=BaseMaterial3D.CULL_DISABLED
		_material=fallback
	var quality := clampi(detail,0,2)
	_pieces.append(_new_piece("PeelingPocket",[37,55,72][quality],[12,16,19][quality]))
	_pieces.append(_new_piece("WestSet",[13,19,25][quality],[7,9,10][quality]))
	_pieces.append(_new_piece("EastSet",[13,19,25][quality],[7,9,10][quality]))
	_mist=Spray.new()
	_mist.name="CrestSpindrift"
	_mist.initialise([52,94,124][quality])
	add_child(_mist)

func _new_piece(label: String,cols: int,steps: int) -> Ribbon:
	var r := Ribbon.new()
	r.node=MeshInstance3D.new()
	r.node.name=label
	r.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.node.material_override=_material
	r.node.mesh=r.mesh
	add_child(r.node)
	r.cols=cols
	r.steps=steps
	var stride := steps+2
	var count := stride*(cols+1)
	r.base.resize(count)
	r.thick.resize(count)
	r.lap.resize(count)
	r.authored_foam.resize(count)
	r.v.resize(count*2)
	r.n.resize(count*2)
	r.colors.resize(count*2)
	r.uv.resize(count*2)
	var tr := PackedInt32Array()
	for i in range(cols+1):
		var age := lerpf(MIN_AGE,MAX_AGE,float(i)/float(cols))
		var power := smoothstep(-39,-25.5,age)*(1.0-smoothstep(10,31,age))
		var close_out := 1.0-smoothstep(-26.5,-8.0,age)
		for j in range(stride):
			var q := maxf(0.0,float(j-1)/float(steps))
			var a := i*stride+j
			var b := a+count
			var scallop := .5+.5*sin(age*.86+1.9*q+.66*sin(age*.31))
			var foam := minf(1.0,power*(.018+smoothstep(.59,1.0,q)*(.40+.55*scallop)+.77*close_out))
			var seam:=Field.seam_mix(age,q)
			r.lap[a]=seam
			r.authored_foam[a]=foam
			r.colors[a]=Color(foam,(.10+.90*power)*seam,q*seam,lerpf(0.25,1.0,close_out))
			r.colors[b]=Color(minf(1.0,foam*1.14),(.10+.90*power)*seam,q*seam,1.0)
			r.uv[a]=Vector2(age*.15,q)
			r.uv[b]=r.uv[a]
			# Crown is bonded to the face and the returning lip is not a zero-thickness sheet.
			r.thick[a]=Field.sheet_thickness(age,q)
			if i==cols or j==stride-1:
				continue
			var ax := a+stride
			var bx := b+stride
			# Clockwise exterior (Godot): the interior faces into the hollow; exterior faces out.
			tr.append_array(PackedInt32Array([a,a+1,ax, a+1,ax+1,ax, b,bx,b+1, b+1,bx,bx+1]))
		if i<cols:
			var tip := i*stride+stride-1
			var tip_x := tip+stride
			tr.append_array(PackedInt32Array([tip,tip+count,tip_x, tip_x,tip+count,tip_x+count]))
	r.idx=tr
	r.mesh.custom_aabb=AABB(Vector3(-41,-10,-59),Vector3(76,24,64))
	return r

func apply_time(t: float) -> void:
	_prepare()
	if not _focus_given and is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam!=null:
			_focus=cam.global_position.x
	var cx := Field.pocket_x_near(_focus,t)
	var centers := [cx,cx-Field.POCKET_SPACING,cx+Field.POCKET_SPACING]
	var state := Vector2(Field.severity,Field.session_phase)
	for k in range(_pieces.size()):
		var r := _pieces[k]
		var center: float=centers[k]
		# Advect every physics tick. In this moving frame the shape varies slowly; re-sample it less often.
		r.node.position.x=center
		var hz := (24.0 if detail>0 else 15.0) if k==0 else (7.5 if detail>0 else 4.0)
		var changed_tile := absf(center-r.last_focus)>Field.POCKET_SPACING*.48
		if changed_tile or state!=r.last_state or t<_last_time or t-r.last>=1.0/hz-0.00001:
			_update_geometry(r,center,t)
			r.last=t
			r.last_focus=center
			r.last_state=state
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var close := cam==null or Vector2(cam.global_position.x-cx,cam.global_position.z-Field.REEF_Z).length_squared()<86.0*86.0
	_mist.refresh(t,_focus,close)
	_last_time=t

func _update_geometry(r: Ribbon,center: float,t: float) -> void:
	var stride := r.steps+2
	var count := r.base.size()
	var offset := Vector3(center,0,0)
	for i in range(r.cols+1):
		var age := lerpf(MIN_AGE,MAX_AGE,float(i)/float(r.cols))
		var s := Field.break_section(center+age,t)
		var seam_z:=s.crest-0.65
		# A small lap is submerged behind the weld; light cannot leak between two tessellations.
		r.base[i*stride]=Vector3(s.x,Field.height_in_column(s.column,seam_z)-0.17,seam_z)-offset
		for j in range(1,stride):
			var idx:=i*stride+j
			var p:=Field.section_point(s,PI*float(j-1)/float(r.steps))
			var fade:=r.lap[idx]
			if fade<1.0:
				# Spent, non-rideable film merges gradually into whitewater on the bed instead of ending in a straight cut.
				p.y=lerpf(Field.height_in_column(s.column,p.z)-.145,p.y,fade)
				var to_crest:float=(p.z-s.crest)*1.05
				var bed_film:float=s.power/(1.0+to_crest*to_crest)
				var ca:=r.colors[idx]
				var cb:=r.colors[idx+count]
				ca.r=lerpf(bed_film,r.authored_foam[idx],fade)
				cb.r=lerpf(bed_film,minf(1.0,r.authored_foam[idx]*1.14),fade)
				r.colors[idx]=ca
				r.colors[idx+count]=cb
			r.base[idx]=p-offset
	for i in range(r.cols+1):
		var prev_row := maxi(0,i-1)*stride
		var next_row := mini(r.cols,i+1)*stride
		for j in range(stride):
			var a := i*stride+j
			var b := a+count
			var across := r.base[i*stride+mini(stride-1,j+1)]-r.base[i*stride+maxi(0,j-1)]
			var along := r.base[next_row+j]-r.base[prev_row+j]
			var normal := across.cross(along).normalized()
			if normal.length_squared()<.5:
				normal=Vector3.UP
			r.v[a]=r.base[a]
			r.v[b]=r.base[a]+normal*r.thick[a]
			r.n[a]=-normal
			r.n[b]=normal
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=r.v
	arrays[Mesh.ARRAY_NORMAL]=r.n
	arrays[Mesh.ARRAY_COLOR]=r.colors
	arrays[Mesh.ARRAY_TEX_UV]=r.uv
	arrays[Mesh.ARRAY_INDEX]=r.idx
	r.mesh.clear_surfaces()
	r.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
