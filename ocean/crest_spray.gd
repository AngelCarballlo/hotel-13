extends MultiMeshInstance3D
## The droplets are born on the physical curling sheet, not on a noise plane.
## One instanced draw; only expired droplets need new transforms as the break peels.
const W := preload("res://ocean/wave_field.gd")
const SPRAY := preload("res://ocean/spindrift.gdshader")
var _phases := PackedColorArray()
var _birth_keys := PackedInt32Array()
var _bucket := INF
var _material := ShaderMaterial.new()
var _state := Vector2(-1,-1)

func initialise(count: int) -> void:
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material.shader=SPRAY
	material_override=_material
	var quad := QuadMesh.new()
	quad.size=Vector2(2,2)
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data=true
	multimesh.mesh=quad
	multimesh.instance_count=count
	multimesh.custom_aabb=AABB(Vector3(-118,-8,-65),Vector3(236,24,65))
	var rng := RandomNumberGenerator.new()
	rng.seed=1809271
	_phases.resize(count)
	_birth_keys.resize(count)
	_birth_keys.fill(-2147483648)
	for i in count:
		var phase := Color(rng.randf(),rng.randf(),rng.randf(),rng.randf_range(.68,1.0))
		_phases[i]=phase
		multimesh.set_instance_custom_data(i,phase)

func refresh(t: float,focus: float,nearby: bool) -> void:
	visible=nearby
	if not nearby:
		return
	_material.set_shader_parameter("ocean_time",t)
	var bucket:=roundf(focus/64.0)*64.0
	var state:=Vector2(W.severity,W.session_phase)
	var reset:=bucket!=_bucket or state!=_state
	_bucket=bucket
	_state=state
	position.x=bucket
	for i in _phases.size():
		var p:=_phases[i]
		var span:=lerpf(.74,1.53,p.g)
		var birth:=floori(t/span+p.r)
		if not reset and _birth_keys[i]==birth:
			continue
		_birth_keys[i]=birth
		var when:=(float(birth)-p.r)*span
		var offset:=lerpf(-17.5,15.0,fposmod(.6180339*i+.271983*birth+p.b*.27,1.0))
		var x:=W.pocket_x_near(focus,when)+offset
		var s:=W.break_section(x,when)
		# Raking spray comes from the crown. A minority of beads break away from the rolling lip.
		var span_angle:=lerpf(.10,.36,p.r) if i%4!=0 else lerpf(.71,.97,p.r)
		var at:=W.section_point(s,PI*span_angle)
		at.x-=bucket
		multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,at))
