extends Node3D
## Lúa & Salitre. Pure presentation: the controller owns the moving surface, heading and bank.
## All joint goals are in the rider's board coordinates (+Y up, -Z nose). No physics is fed back.
const RIDER_MODEL := preload("res://presentation/lua.glb")
const BOARD_MODEL := preload("res://presentation/salitre.glb")

var _arcade_pose := false
var _skeleton: Skeleton3D
var _board: Node3D
var _leash: MultiMesh
var _bones := {}
var _bind := PackedVector3Array()
var _walk := 1.0
var _prone := 0.0
var _tuck := 0.0
var _air := 0.0
var _air_elapsed := 0.0
var _jump_dynamics := 0.0
var _landing_follow := 0.0
var _wipe := 0.0
var _charge := 0.0
var _turn := 0.0
var _phase := 0.0
var _breath := 0.0
var _paddling := true
var _landing := 0.0
var _wipe_progress := 0.0
var _first := true
var _rear_ankle := Vector3.ZERO
var _settle := 0.0
var _settle_target := 0.0

func _ready() -> void:
	var model := RIDER_MODEL.instantiate()
	model.name = "Lua"
	add_child(model)
	_skeleton = model.find_child("Skeleton3D", true, false)
	_board = BOARD_MODEL.instantiate()
	_board.name = "Salitre"
	add_child(_board)
	# Imported glTF pigments are linear. Let the Compatibility vertex shader
	# lift them into its sRGB lighting space just once per vertex, not per pixel.
	for prop in [model, _board]:
		var surface := ShaderMaterial.new()
		surface.shader = preload("res://presentation/saltwash.gdshader")
		surface.set_shader_parameter("roughness", .78 if prop == model else .47)
		var mesh: MeshInstance3D = prop.find_children("*","MeshInstance3D",true,false)[0]
		mesh.material_override = surface
	_bind.resize(_skeleton.get_bone_count())
	for i in _skeleton.get_bone_count():
		_bones[String(_skeleton.get_bone_name(i))] = i
		_bind[i] = _skeleton.get_bone_global_rest(i).origin
	_make_leash()
	apply_pose(0.0, &"walk", Vector3.ZERO, 0.0, Vector3.UP, 0.0)

## The feet and leash stay in deck space. Only length and beam change.
func set_board_profile(kind: StringName) -> void:
	match kind:
		&"fish": _board.scale = Vector3(1.09, 1., .91)
		&"gun": _board.scale = Vector3(.94, 1., 1.17)
		&"longboard": _board.scale = Vector3(1.07, 1., 1.33)
		_: _board.scale = Vector3.ONE

func reset_pose() -> void:
	_first = true
	_wipe = 0.
	_air = 0.
	_air_elapsed = 0.
	_landing_follow = 0.
	_turn = 0.
	_charge = 0.
	_settle = 0.
	_tuck = 0.

func set_arcade_pose(enabled: bool) -> void:
	if _arcade_pose != enabled:
		_arcade_pose = enabled
		# Arcade can open already on the board, not in the ready() beach pose.
		_first = true

## The actual torso centre is available to the camera even on a steep face.
func camera_anchor_world() -> Vector3:
	return _skeleton.to_global(_skeleton.get_bone_global_pose(_bones.Chest).origin) if _skeleton else global_position+Vector3.UP*.85

func set_context(paddling: bool, landing_compression: float, wipeout_progress: float,
		deck_submergence: float = 0.0, planing: float = 1.0, slow_surf_time: float = 0.0) -> void:
	_paddling = paddling
	_landing = clampf(landing_compression, 0.0, 1.0)
	_wipe_progress = clampf(wipeout_progress, 0.0, 1.0)
	# This is a ready-to-paddle stance, not a second gameplay state. A wet rail
	# while the rest of the board planes, or an overhead tube, cannot trigger it.
	var flooded := smoothstep(.005,.050,deck_submergence)*(1.0-smoothstep(.18,.65,planing))
	var waiting := .72*smoothstep(.14,.80,slow_surf_time)
	_settle_target = maxf(flooded,waiting)

func apply_pose(delta: float, state: StringName, velocity: Vector3, charge: float, surface_normal: Vector3, steer: float) -> void:
	if not _skeleton:
		return
	var dt := clampf(delta, 0, 0.1)
	var blend := 1.0 if _first else 1.0-exp(-8.2*dt)
	_first = false
	_walk = lerpf(_walk, float(state == &"walk"), blend)
	_prone = lerpf(_prone, float(state == &"swim" or state == &"paddle"), blend)
	_air = lerpf(_air, float(state == &"air"), blend)
	var wipe_rate := 19.0 if _arcade_pose and state != &"wipeout" else 12.0
	_wipe = lerpf(_wipe, float(state == &"wipeout"), 1.0-exp(-wipe_rate*dt))
	_charge = lerpf(_charge, clampf(charge,0,1), 1.0-exp(-12.0*dt))
	_turn = lerpf(_turn, clampf(steer,-1,1), 1.0-exp(-8.0*dt))
	var speed := Vector2(velocity.x,velocity.z).length()
	var step := smoothstep(0.06,2.4,speed)
	var frequency := lerpf(3.35 + minf(speed,3.8)*1.30, 2.8 + minf(speed,3.0)*.89,_prone)
	_phase = fmod(_phase+dt*frequency,TAU)
	_breath = fmod(_breath+dt*1.72,TAU)
	var surf := clampf(1.0-_walk-_prone,0,1)
	# Read actual flight and contact, not a time-warp or a second animation
	# of the board. Distinguish takeoff, the compact apex, then reaching to
	# catch the surface; the compressed touch lasts through the first carve.
	var flying := state == &"air"
	var just_entered := flying and _air_elapsed<=0.0
	if just_entered:
		_jump_dynamics = smoothstep(1.0,3.8,velocity.y)
	_air_elapsed = _air_elapsed+dt if flying else 0.0
	if not flying and _air<.035:
		_jump_dynamics = 0.0
	var ascent := _jump_dynamics*_air*(1.0-smoothstep(.035,.21,_air_elapsed)) if flying else 0.0
	var apex := smoothstep(.10,.27,_air_elapsed)*(1.0-smoothstep(.30,2.4,absf(velocity.y)))
	_tuck = lerpf(_tuck,apex if flying else 0.0,1.0-exp(-14.0*dt))
	var tuck := _air*_tuck
	var descent := _air*smoothstep(.35,2.7,-velocity.y) if flying else 0.0
	var contact := _landing*maxf(_jump_dynamics,.52 if _arcade_pose else 0.0) if state==&"surf" else 0.0
	var follow := 24.0 if contact>_landing_follow else 12.0
	_landing_follow = lerpf(_landing_follow,contact,1.0-exp(-follow*dt))
	var compression := clampf(.24*smoothstep(2,9,speed) + .64*tuck + .10*descent + .05*absf(_turn)
		+ .48*_landing + .27*_landing_follow + .80*_charge, 0, 1.18)
	# A grounded weight shift and slightly asymmetrical stance, not a held A-pose.
	var carve := smoothstep(1.0,7.0,speed)*(1.0-_air)*surf
	var local_frame := global_basis.orthonormalized().transposed()
	var local_flow := local_frame*velocity
	# Look down the actual line before the shoulders follow; do not spin the head on a skid.
	var look := clampf(atan2(-local_flow.x,maxf(-local_flow.z,1.0)),-.62,.62)*carve
	var rail_load := _turn*carve
	var body_roll := -.19*_turn-.21*rail_load+.10*clampf((local_frame*surface_normal).x,-.75,.75)
	var world_up_local := (local_frame*Vector3.UP).normalized()
	var slope := acos(clampf(world_up_local.y,-1.0,1.0))
	# Keep the torso in the hollow while the rail follows a steep face. The soles still bind to the deck.
	var rail_stance := surf * (1.0-_air) * (1.0-_wipe)
	var desired_settle := _settle_target if state==&"surf" else 0.0
	var settle_rate := 24.0 if desired_settle>_settle else 9.0
	_settle = lerpf(_settle,desired_settle,1.0-exp(-settle_rate*dt))
	var settle := _settle*rail_stance
	var balance := smoothstep(.08,.72,slope)*rail_stance
	var righting := Quaternion(Vector3.UP,world_up_local) if world_up_local.y > -.93 else Quaternion.IDENTITY
	var righting_hips := Quaternion.IDENTITY.slerp(righting,.60*balance)
	compression += .55*balance+.24*carve+.23*absf(rail_load)
	# On a fast, clean line the rider folds low over the front foot; a carve,
	# takeoff or touchdown releases the trim back into the existing balance pose.
	var fast_trim := smoothstep(7.,15.,speed)*rail_stance*(1.-absf(_turn))*(1.-_landing)*(1.-settle)
	compression += .32*fast_trim
	var hips := Vector3(.032+.116*rail_load, .804-.269*compression+.007*sin(_breath), -.067*carve+.055*compression)
	hips.z -= .085*fast_trim
	hips = hips.lerp(Vector3(.015,.44,-.055),settle)
	# Correct balance about the belt, not the board origin: rotating a long
	# vertical lever flung the pelvis across the deck and straightened the outside leg.
	var pivot := Vector3.UP*hips.y*.72
	hips = pivot+righting_hips*(hips-pivot)
	var hips_walk := Vector3(.024*cos(_phase)*step, .865+.023*absf(cos(_phase))*step, .012)
	hips = hips.lerp(hips_walk,_walk)
	hips = hips.lerp(Vector3(.010*cos(_phase),.192+.008*cos(_phase*2),.12),_prone)
	hips += Vector3(.020,-.060,-.024)*_air
	hips += Vector3(.014,.028,-.044)*ascent
	hips += Vector3(-.018,-.015,-.034)*descent
	var spill := smoothstep(.02,.78,_wipe_progress)
	# Body and board part in opposite directions, then the leash pulls taut.
	var toss := sin(PI*smoothstep(.0,.68,_wipe_progress)) if _arcade_pose else 0.
	var tail := sin(PI*smoothstep(.08,.92,_wipe_progress)) if _arcade_pose else 0.
	hips = hips.lerp(Vector3(.11+.58*spill+.45*toss,.77-.89*spill+.79*toss,.23*spill+.39*toss),_wipe)
	_skeleton.set_bone_pose_position(_bones.Hips,hips)

	var hiprot := _rot(-.10-.12*compression,-1.18+.14*rail_load,body_roll*.52)
	var chestrot := _rot(-.30-.36*compression-.13*fast_trim,-.69+.38*look-.20*rail_load,body_roll)
	var headrot := _rot(-.075+.13*compression,-.19+.78*look-.37*rail_load,body_roll*.26)
	chestrot = chestrot.slerp(_rot(.055,-.78,body_roll),ascent*.80)
	chestrot = chestrot.slerp(_rot(-.58,-.77,body_roll),tuck*.58+descent*.33)
	headrot = headrot.slerp(_rot(-.17,-.28,body_roll*.25),descent*.75+_landing_follow*.20)
	hiprot = hiprot.slerp(_rot(-.34,-.94,body_roll*.40),settle)
	chestrot = chestrot.slerp(_rot(-.75,-.53,body_roll*.30),settle)
	headrot = headrot.slerp(_rot(-.24,-.21,body_roll*.25),settle)
	hiprot = hiprot.slerp(_rot(-.035+.016*cos(_phase*2)*step,.09*cos(_phase)*step,.023*sin(_phase)*step),_walk)
	chestrot = chestrot.slerp(_rot(-.058-.025*step,-.08*cos(_phase)*step,0),_walk)
	headrot = headrot.slerp(_rot(-.02+.015*sin(_breath),-.08+.047*sin(_breath*.8),0),_walk)
	hiprot = hiprot.slerp(_rot(-1.39,0,.055*cos(_phase)),_prone)
	chestrot = chestrot.slerp(_rot(-1.18,0,.16*cos(_phase)),_prone)
	headrot = headrot.slerp(_rot(-.56,.19*sin(_phase),.06*cos(_phase)),_prone)
	hiprot = hiprot.slerp(_rot(-.42-.73*spill,-.93, .35+1.00*spill),_wipe)
	chestrot = chestrot.slerp(_rot(-.54-.68*spill,-.63,.40+1.03*spill),_wipe)
	headrot = headrot.slerp(_rot(-.37-.50*spill,-.24,.48+.83*spill),_wipe)
	hiprot = righting_hips*hiprot
	chestrot = Quaternion.IDENTITY.slerp(righting,.86*balance)*chestrot
	headrot = Quaternion.IDENTITY.slerp(righting,.91*balance)*headrot
	_joint("Hips",hiprot)
	_joint("Spine",hiprot.slerp(chestrot,.50))
	_joint("Chest",chestrot)
	_joint("Neck",chestrot.slerp(headrot,.52))
	_joint("Head",headrot)

	# Board lies under the feet only at sea. In the sand it rests under the right arm.
	var board_pos := Vector3.ZERO.lerp(Vector3(.281,.825,.015),_walk)
	var board_q := Quaternion.IDENTITY.slerp(_rot(-.05,-.10,1.43),_walk)
	var wind_pitch := .105 + clampf(velocity.y*.013,-.064,.050)
	var aerial_q := Quaternion.IDENTITY.slerp(_rot(wind_pitch,.043*_turn,-.055*_turn),_air)
	board_q = aerial_q*board_q
	board_pos = board_pos.lerp(Vector3(-.14*spill-.45*tail,.012+.64*tail,-.30*spill-.27*tail),_wipe)
	board_q = board_q.slerp(_rot(-.05+.31*spill+.74*tail,.13*spill-.86*tail,-.12-.50*spill-1.05*tail),_wipe)
	_board.position = board_pos
	_board.quaternion = board_q

	for side in [-1,1]:
		var suffix := "L" if side < 0 else "R"
		var sg := float(side)
		var cyc := _phase + (0.0 if side < 0 else PI)
		var stride := sin(cyc)
		# A real two-link solution keeps both soles on their fixed marks, including full load.
		var foot := Vector3(.025 + .052*sg,.112,.370*sg)
		var foot_q := _rot(.025,-.72 if side<0 else -1.31, .035*sg)
		var walkfoot := Vector3(.110*sg,.091+maxf(0.0,cos(cyc))*.145*step,.018-.302*stride*step)
		foot = foot.lerp(walkfoot,_walk)
		foot_q = foot_q.slerp(_rot(.37*sin(cyc+.47)*step, -.032*sg, .025*sg),_walk)
		foot = foot.lerp(Vector3(sg*.118,.112+.055*sin(cyc),.87+.04*cos(cyc)),_prone)
		foot_q = foot_q.slerp(_rot(-1.36+.17*sin(cyc),0,0),_prone)
		foot = aerial_q*foot
		foot_q = aerial_q*foot_q
		foot = foot.lerp(hips+Vector3(-.36-.10*sg,-.28+.18*sg,.24*sg),_wipe)
		var old_knee := Vector3(.78,0,-.17+sg*.21)
		# Lead knee follows the nose; rear knee opens towards the tail. Turning
		# the legs in exactly one plane made both shins read as one at chase distance.
		var carving_knee := Vector3(.68+.21*rail_load,.03,-.84) if side<0 else Vector3(.52+.20*rail_load,.06,.73)
		var knee := old_knee.lerp(carving_knee,rail_stance).lerp(Vector3(sg*.08,.05,-1),_walk)
		knee = knee.lerp(Vector3(.82,.43,-.50 if side<0 else .44),settle)
		knee = knee.lerp(Vector3(.92,.44,-.69 if side<0 else .63),tuck)
		knee = knee.lerp(Vector3(.79,.19,-.45 if side<0 else .32),descent*.48)
		knee = knee.lerp(Vector3(.18*sg,-1,.12),_prone)
		knee = knee.lerp(Vector3(.6,.4,-1),_wipe)
		_two_link("UpperLeg"+suffix,"Shin"+suffix,"Foot"+suffix,foot,knee)
		_joint("Foot"+suffix,foot_q)
		if side>0:
			_rear_ankle = _skeleton.get_bone_global_pose(_bones.FootR).origin

		# The shoulders twist independently. Stroke reaches, catches, pulls and recovers.
		var shrug := .05*surf + .15*_prone*cos(cyc)
		_joint("Collar"+suffix, chestrot*_rot(-.04*_charge,0,sg*shrug))
		var shoulder := _skeleton.get_bone_global_pose(_bones["UpperArm"+suffix]).origin
		var rhythm := .016*sin(_breath+sg*1.3)
		var reach := Vector3(.10 if side<0 else -.055,(-.145 if side<0 else -.267)+rhythm+sg*_turn*.115,(.415-.040*compression)*sg)
		# Point the forward hand down the line; the trailing hand counterweights
		# across the rail. Wrists receive the lean slightly before elbows lock.
		var carving_reach := Vector3(.25,-.16+rhythm,-.37) if side<0 else Vector3(-.30,-.26+rhythm,.27)
		carving_reach += Vector3(-sg*.05,-.095,-.07)*fast_trim
		carving_reach += Vector3(.08,-.09,.025*sg)*_charge
		carving_reach.y += sg*rail_load*.24
		carving_reach.z += rail_load*.095
		carving_reach.x += sg*rail_load*.075
		reach = reach.lerp(carving_reach,rail_stance)
		reach.x += .13*_turn
		var wrist := shoulder + Quaternion.IDENTITY.slerp(righting,.70*balance)*reach
		var elbow := Vector3(-.57,.14,-.27) if side<0 else Vector3(-.22,-.52,.62)
		var surf_elbow := Vector3(-.43,-.29,-.47) if side<0 else Vector3(-.43,-.08,.72)
		elbow = elbow.lerp(surf_elbow,rail_stance)
		# Lower the hands toward the rails; the two-link legs keep both feet on
		# their existing deck marks until the controller actually changes state.
		wrist = wrist.lerp(Vector3(sg*.25,.205,-.29 if side<0 else .13),settle)
		elbow = elbow.lerp(Vector3(sg*.46,.14,.53),settle)
		var walkw := Vector3(.205*sg,.905-.033*step, .028+.226*stride*step)
		if side>0:
			walkw = Vector3(.279,.650,.073+.022*stride*step)
		wrist = wrist.lerp(walkw,_walk)
		elbow = elbow.lerp(Vector3(.40*sg,-.20,.95),_walk)
		var p := cyc
		var recover := maxf(0.0,sin(p))
		var stroke_amp := 1.0 if _paddling else .88
		var pull := maxf(-sin(p),0.0)
		# Fingers dig below the rail during the pull, then clear it with a high bent elbow.
		var paddlew := Vector3(sg*(.258+.123*recover+.068*pull),.119+.249*recover-.166*pull,-.32-.46*cos(p)*stroke_amp)
		wrist = wrist.lerp(paddlew,_prone)
		elbow = elbow.lerp(Vector3(.56*sg,.22+.95*recover,.03),_prone)
		# Different lead/trail arms keep the silhouette alive and visibly
		# counterbalance the unchanged deck; IK never draws locked elbows.
		var launch_hand := Vector3(.28,.11,-.33) if side<0 else Vector3(-.36,.05,.22)
		var apex_hand := Vector3(.39,-.14,-.27) if side<0 else Vector3(-.31,-.23,.20)
		var catch_hand := Vector3(.35,-.19,-.31) if side<0 else Vector3(-.42,-.10,.14)
		wrist = wrist.lerp(shoulder+launch_hand,ascent*.88)
		wrist = wrist.lerp(shoulder+apex_hand,tuck*.88)
		wrist = wrist.lerp(shoulder+catch_hand,descent*.94)
		wrist = wrist.lerp(shoulder+Vector3(.32*sg,-.28,-.20 if side<0 else .17),_landing_follow*.72)
		elbow = elbow.lerp(Vector3(-.47,.05,-.42) if side<0 else Vector3(-.25,.04,.62),tuck*.70+descent*.42)
		wrist = wrist.lerp(hips+Vector3(.32*sg+.35*sg*toss,.25+.2*sg+.42*toss,-.43*sg),_wipe)
		elbow = elbow.lerp(Vector3(.75*sg,.4,-.14),_wipe)
		_two_link("UpperArm"+suffix,"ForeArm"+suffix,"Hand"+suffix,wrist,elbow)
		var parent_q := _rotation_of(_bones["ForeArm"+suffix])
		_joint("Hand"+suffix,parent_q*_rot(.16-.25*_prone,-.12*sg,.07*sg))
	_update_leash()

func _two_link(a: String, b: String, c: String, requested: Vector3, pole_direction: Vector3) -> void:
	var ai: int = _bones[a]
	var bi: int = _bones[b]
	var ci: int = _bones[c]
	var start := _skeleton.get_bone_global_pose(ai).origin
	var av := _bind[bi]-_bind[ai]
	var bv := _bind[ci]-_bind[bi]
	var l1 := av.length()
	var l2 := bv.length()
	var ray := requested-start
	if ray.length_squared()<.00001:
		return
	var aim := ray.normalized()
	var d := clampf(ray.length(),absf(l1-l2)+.001,l1+l2-.0004)
	var cp := (l1*l1-l2*l2+d*d)/(2.0*d)
	var pole := pole_direction-aim*pole_direction.dot(aim)
	if pole.length_squared()<.0001:
		pole = aim.cross(Vector3.RIGHT if absf(aim.x)<.8 else Vector3.FORWARD)
	var mid := start+aim*cp+pole.normalized()*sqrt(maxf(0.0,l1*l1-cp*cp))
	var p := _rotation_of(_skeleton.get_bone_parent(ai))
	var upper := Quaternion((p*av).normalized(),(mid-start).normalized())*p
	_joint_index(ai,upper)
	var lower := Quaternion((upper*bv).normalized(),(start+aim*d-mid).normalized())*upper
	_joint_index(bi,lower)

func _joint(n: String, q: Quaternion) -> void:
	_joint_index(_bones[n],q)

func _joint_index(idx: int, q: Quaternion) -> void:
	var parent := _skeleton.get_bone_parent(idx)
	_skeleton.set_bone_pose_rotation(idx, (_rotation_of(parent).inverse()*q).normalized())

func _rotation_of(idx: int) -> Quaternion:
	return _skeleton.get_bone_global_pose(idx).basis.get_rotation_quaternion() if idx>=0 else Quaternion.IDENTITY

static func _rot(pitch: float, yaw: float, roll: float) -> Quaternion:
	return Basis.from_euler(Vector3(pitch,yaw,roll)).get_rotation_quaternion()

func _make_leash() -> void:
	var segment := CylinderMesh.new()
	segment.radial_segments = 5
	segment.rings = 0
	segment.top_radius = .004
	segment.bottom_radius = .004
	segment.height = 1.0
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color("#3d4036")
	rubber.roughness = .85
	segment.material = rubber
	_leash = MultiMesh.new()
	_leash.transform_format = MultiMesh.TRANSFORM_3D
	_leash.mesh = segment
	_leash.instance_count = 8
	var leash_instance := MultiMeshInstance3D.new()
	leash_instance.name = "Rail leash"
	leash_instance.multimesh = _leash
	leash_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(leash_instance)

func _update_leash() -> void:
	var start := _board.transform*Vector3(.087,.057,.839)
	var finish := _rear_ankle+Vector3(.023,.024,.016)
	finish = finish.lerp(_board.transform*Vector3(.14,.059,.40),_walk)
	var bow := Vector3(.19, -.04, .20).lerp(_board.basis*Vector3(.09,.022,.13),_walk)
	var prev := start
	for i in 8:
		var t := float(i+1)/8.0
		var next := start.lerp(finish,t)+bow*sin(PI*t)
		var d := next-prev
		if d.length_squared()<.0000001:
			d = Vector3.UP*.0005
		var y := d.normalized()
		var right := y.cross(Vector3.FORWARD if absf(y.z)<.88 else Vector3.RIGHT).normalized()
		var basis_segment := Basis(right,y*d.length(),right.cross(y))
		_leash.set_instance_transform(i,Transform3D(basis_segment,(prev+next)*.5))
		prev = next
