extends Node3D
## Splashing sheet attached to the measured shoreward crest, not a second water field.
## face_at(x,z) is the authoritative current HydroCore sample: (height, u_z, depth, bed).
## The depth-integrated solver does not resolve overturning: herein a thin, decelerating
## jet closes under gravity in the measured crest's moving frame. All units are SI.

signal breaking_sample(point: Vector3, flow: Vector3, dissipation_j: float)
## First physical touchdown of a returning sheet, not a continuous spray tick.
## Accumulate for the next field epoch; never change the bulk during advance().
signal reentry(point: Vector3, incident_velocity: Vector3, spread_m: float, impulse_ns: float, travel_age_s: float)

const PARTS := 20
const STRIDE := PARTS+1
const EARTH_G := 9.81
const RHO := 1025.0
const BREAKER_INDEX := 0.78
const DZ := 0.80
const BURIED := .065
const TOUCH_BURIED := .013
const NO_CONTACT := Vector2(1.0,0.0)
const ACTIVE := .045

class Section:
	var x := 0.0
	var hint := NAN
	var edge_weight := 0.0
	var z := 0.0
	var peak_z := 0.0
	var spill := 0.0
	var y := 0.0
	var c := 0.0
	var depth := 0.0
	var height := 0.0
	var slope := 0.0
	var strength := 0.0
	var shedding_for := 0.0
	var foam := 0.0
	var weld_depth := 0.0
	var dry_time := .20
	var touched := false
	var low_z := 0.0
	var high_z := 0.0
	var tracked := false
	var inner := PackedVector3Array()
	var outer := PackedVector3Array()
	var velocities := PackedVector3Array()
	var inner_contact := PackedVector2Array()
	var outer_contact := PackedVector2Array()

class EdgeHit:
	var y: float
	var normal: Vector3
	var velocity: Vector3

const Plunge := preload("res://water/v2/plunging_wave.gd")
var plunge: Plunge
var _face_at: Callable
var _surface_at: Callable
var _bed_at: Callable
var _surface_contact: Callable
var _bulk_velocity: Callable
var _bulk_normal: Callable
var _gravity := EARTH_G
var _density := RHO
var _kinematic_viscosity := .012
var _period := 8.0
var _spacing := 1.0
var _time := 0.0
var _sections: Array[Section] = []
var defer_draw := false
var _first_draw_row := 0
var _last_draw_row := -1
var _mesh_pending := false
var _crest_mesh := ArrayMesh.new()
var _renderer := MeshInstance3D.new()
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _colors := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _indices := PackedInt32Array()

func _ready() -> void:
	_prepare_renderer()

func _prepare_renderer() -> void:
	if _renderer.get_parent()!=null: return
	_renderer.name="BreakingSheet"
	_renderer.mesh=_crest_mesh
	_renderer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var water := StandardMaterial3D.new()
	water.albedo_color=Color(.14,.55,.49)
	water.roughness=.30
	_renderer.material_override=water
	add_child(_renderer)

func set_water_material(material:Material) -> void:
	_prepare_renderer()
	_renderer.material_override=material

## Optional material-vertical velocity and normal from the same authoritative
## bulk field; useful with the full stage's previous physical snapshot.
func set_surface_sampler(height_at:Callable, height_and_depth := Callable()) -> void:
	_surface_at=height_at
	_surface_contact=height_and_depth

## Optional analytic bathymetry of the same field. Helps signed contact
## vertices reuse an already measured surface instead of rebuilding a flow.
func set_bed_sampler(height_at:Callable)->void:
	_bed_at=height_at

## SI. The viscosity is effective nearshore mixing, not a new resistance
## on the airborne ballistic path. Density scales impulse, not gravity.
func set_contact_medium(density_kg_m3:float,kinematic_viscosity_m2_s:float)->void:
	if is_finite(density_kg_m3):_density=clampf(density_kg_m3,500.0,1500.0)
	if is_finite(kinematic_viscosity_m2_s):_kinematic_viscosity=clampf(kinematic_viscosity_m2_s,0.0,.35)

func set_bulk_samplers(velocity_at:Callable, normal_at:Callable) -> void:
	_bulk_velocity=velocity_at
	_bulk_normal=normal_at

## break_hint(x) is a bathymetric onset estimate; it does not supply time, phase,
## imposed crest position, or a switch to an independent wave. NaN means no zone.
func configure(face_at:Callable, break_hint:Callable, x_min:float, x_max:float, spacing:float=1.35, gravity:float=EARTH_G, period:float=8.0) -> void:
	_face_at=face_at
	_gravity=maxf(.1,gravity)
	_period=clampf(period,1.0,20.0)
	_sections.clear()
	_crest_mesh.clear_surfaces()
	_renderer.visible=false
	var width:=maxf(.5,x_max-x_min)
	var cells:=clampi(ceili(width/maxf(.55,spacing)),1,192)
	_spacing=width/float(cells)
	for i in range(cells+1):
		var s:=Section.new()
		s.x=x_min+_spacing*i
		s.hint=float(break_hint.call(s.x)) if break_hint.is_valid() else NAN
		# The finite modelling window still fades into bulk at both sides. Do
		# not close an otherwise open tube with an artificial vertical end cap.
		s.edge_weight=smoothstep(0.0,minf(width*.21,4.7),_spacing*mini(i,cells-i))
		s.inner.resize(STRIDE)
		s.outer.resize(STRIDE)
		s.velocities.resize(STRIDE)
		s.inner_contact.resize(STRIDE)
		s.outer_contact.resize(STRIDE)
		_sections.append(s)

func advance(dt:float, t:float) -> void:
	if not _face_at.is_valid() or _sections.is_empty() or dt<=0.0: return
	_prepare_renderer()
	_time=t
	var step:=minf(dt,.10)
	var low_row:=_sections.size()
	var high_row:=-1
	for row in _sections.size():
		var s:=_sections[row]
		if plunge:
			plunge.roll(self,s,step,t)
			if s.strength>ACTIVE:
				low_row=mini(low_row,row)
				high_row=row
			continue
		var activation:=_track(s,step)*s.edge_weight
		var response:=2.8 if activation>s.strength else 3.9
		s.strength=move_toward(s.strength,activation,response*step)
		if activation>ACTIVE:
			s.shedding_for=minf(2.0,s.shedding_for+step)
		elif s.strength<ACTIVE:
			s.shedding_for=0.0
		# Depth-exceeding wave energy flux lost to the breaker: watts per crest metre.
		var excess:=maxf(0.0,s.height*s.height-pow(BREAKER_INDEX*s.depth,2.0))
		var loss_per_metre:=_density*_gravity*excess/8.0*maxf(0.0,s.c*.54)*s.strength
		var aeration:=.35+.65*(1.0-exp(-loss_per_metre/6500.0))
		s.foam=lerpf(s.foam,aeration,1.0-exp(-8.0*step))
		_curve(s,step)
		if s.strength>ACTIVE:
			low_row=mini(low_row,row)
			high_row=row
			var lost:=loss_per_metre*_spacing*dt
			if lost>.015: breaking_sample.emit(s.outer[PARTS],s.velocities[PARTS],lost)

	_first_draw_row=low_row
	_last_draw_row=high_row
	_mesh_pending=true
	if not defer_draw: present_mesh()

func present_mesh() -> void:
	if not _mesh_pending: return
	_mesh_pending=false
	_renderer.visible=_last_draw_row>=0
	if _last_draw_row>=0:
		# Keep one collapsing neighbour per side. Inactive rows elsewhere carry
		# no triangles and are neither uploaded nor shaded.
		_write_mesh(maxi(0,_first_draw_row-1),mini(_sections.size()-1,_last_draw_row+1))
	elif _crest_mesh.get_surface_count()>0:
		_crest_mesh.clear_surfaces()

func _sample(x:float,z:float) -> Vector4:
	return _face_at.call(x,z)

func _elevation(x:float,z:float) -> float:
	return float(_surface_at.call(x,z)) if _surface_at.is_valid() else _sample(x,z).x

func _track(s:Section,dt:float) -> float:
	var hint:=s.hint
	var left_y:=0.0
	var mid_y:=0.0
	var best_z:=INF
	var score:=INF
	if is_finite(hint):
		var predictor:=s.peak_z+maxf(.0,s.c)*dt if s.tracked else hint-1.6
		if s.tracked:
			# Exact short circuit of the same seven-station search: the adjacent
			# neighbours cannot also be local maxima, the far stations lose
			# >= 1.2m of distance rank versus <= 0.4m of height bonus.
			var left:=_elevation(s.x,predictor-DZ)
			var center:=_elevation(s.x,predictor)
			var right:=_elevation(s.x,predictor+DZ)
			if center>=left and center>right+.00005 and center>.075:
				var fit:=left-2.0*center+right
				var offset:=clampf(.5*(left-right)/minf(-.00001,fit),-.49,.49)*DZ
				var location:=predictor+offset
				if location<-1.5 or absf(location-hint)<11.5:best_z=location
		if best_z==INF:
			var start:=predictor-2.4 if s.tracked else hint-11.2
			var count:=7 if s.tracked else 29
			left_y=_elevation(s.x,start-DZ)
			mid_y=_elevation(s.x,start)
			for i in range(count):
				var z:=start+i*DZ
				var top:=_elevation(s.x,z+DZ)
				if mid_y>=left_y and mid_y>top+.00005 and mid_y>.075:
					var fit:=left_y-2.0*mid_y+top
					var offset:=clampf(.5*(left_y-top)/minf(-.00001,fit),-.49,.49)*DZ
					var location:=z+offset
					var rank:=absf(location-predictor)-minf(1.0,mid_y)*.4
					if rank<score and ((s.tracked and location<-1.5) or absf(location-hint)<11.5):
						best_z=location
						score=rank
				left_y=mid_y
				mid_y=top
	if best_z==INF or (s.strength>ACTIVE and absf(best_z-s.peak_z)>1.05):
		# No snap to a different delivery of swell while a jet is still airborne.
		s.tracked=false
		if s.strength>ACTIVE:
			s.z+=maxf(0.0,s.c)*dt
			s.peak_z+=maxf(0.0,s.c)*dt
			s.y=_elevation(s.x,s.z)
		return 0.0
	var crest:=_sample(s.x,best_z)
	var rest:=maxf(.08,-crest.w)
	var celerity:=sqrt(_gravity*rest)
	var continuous:=s.tracked
	if continuous:
		var measured:=clampf((best_z-s.peak_z)/dt,-celerity*.3,celerity*1.6)
		s.c=lerpf(s.c,measured,1.0-exp(-8.0*dt))
	else:
		s.c=celerity
	s.tracked=true
	s.peak_z=best_z
	# Peak-to-nearest trough and maximum downhill slope ahead of the same crest.
	var last:=crest.x
	var minimum:=last
	var slope:=0.0
	var shoulder_weight:=0.0
	var shoulder_sum:=0.0
	# The trough is roughly half a wavelength ahead, not at a fixed metre probe.
	# Stop once it rises again, and never count dry terrain as a negative trough.
	var span:=clampf(.57*_period*celerity,8.0,34.0)
	for i in range(1,ceili(span/.78)+1):
		var front:=_sample(s.x,best_z+.78*i)
		if front.z<.035:break
		var next:=front.x
		var grade:=(last-next)/.78
		slope=maxf(slope,grade)
		# SWE crests can be broad flat-topped bores. Water sheds at the upper
		# forward shoulder with the actual downhill acceleration, not at an
		# arbitrary global maximum sitting several metres behind that face.
		if grade>.17 and crest.x-last<.38*rest and i<=12:
			var w:=grade*grade*grade
			shoulder_weight+=w
			shoulder_sum+=w*(i-.78)*.78
		minimum=minf(minimum,next)
		last=next
		if i>5 and next>minimum+.025:break
	s.height=maxf(0.0,crest.x-minimum)
	s.slope=slope
	var shoulder:=clampf(shoulder_sum/maxf(.001,shoulder_weight),0.0,8.0)
	s.spill=lerpf(s.spill,shoulder,1.0-exp(-7.0*dt)) if continuous else shoulder
	s.z=best_z+s.spill
	var lip:=_sample(s.x,s.z)
	s.y=lip.x
	s.weld_depth=lip.z
	s.depth=maxf(.08,-lip.w)
	var forward:=maxf(.6,s.c)
	# Upstream crest flux (not the already aerating leading edge) fuels shedding.
	return (smoothstep(.74,.87,s.height/rest)*smoothstep(.063,.21,slope)
		*smoothstep(.085,.245,crest.y/forward)*smoothstep(.22,.61,s.c/celerity)
		*smoothstep(.46,1.65,s.depth))

func _curve(s:Section,dt:float) -> void:
	if s.strength<=ACTIVE:
		var submerged:=Vector3(s.x,s.y-BURIED,s.z)
		s.inner.fill(submerged)
		s.outer.fill(submerged)
		s.velocities.fill(Vector3.ZERO)
		s.inner_contact.fill(Vector2(-BURIED,s.weld_depth))
		s.outer_contact.fill(Vector2(-BURIED,s.weld_depth))
		_mark_dry(s,dt)
		s.low_z=s.z; s.high_z=s.z
		return
	# Surface jet head is bounded by the measured pressure head. HydroCore's u
	# is depth-averaged; it gates shedding but is not mistaken for the crest jet.
	var c:=maxf(.9,s.c)
	var head:=maxf(.025,s.height-.18*s.depth)
	var launch_speed:=sqrt(2.0*_gravity*head)*(.72+.28*s.strength)
	# Split the available pressure head into shoreward and upward jet velocity;
	# a steep front pitches and rises farther than a low spilling swell.
	var angle:=lerpf(.52,.84,smoothstep(.13,.88,s.slope))
	var jet:=c+launch_speed*cos(angle)
	var up:=launch_speed*sin(angle)
	# In the crest frame the jet overshoots, then aeration slows it enough for
	# the crest to catch it. Its timescale comes from the measured gravity head.
	var fall_time:=sqrt(2.0*s.height/_gravity)
	var turning:=maxf(.14,.92*fall_time)
	var drag:=log(jet/c)/turning
	var end:=minf(s.shedding_for,clampf(turning*1.83,.44,1.85))
	# Launch continuously, then trim the free sheet at its re-impact on the
	# same face that the rider reads. This is not a collider on a height max.
	var prior:=0.0
	var clipped:=false
	var had_air:=false
	var impact:=Vector4.ZERO
	var maturity:=smoothstep(ACTIVE,.71,s.strength)
	for j in range(1,PARTS+1):
		var age:=end*float(j)/PARTS
		var q:=_jet_trace(s,age,c,jet,up,drag,maturity,true)
		if age>.08 and q.y-q.z>.045:had_air=true
		if age>.08 and q.y<=q.z:
			var lo:=prior
			var hi:=age
			for k in range(7):
				var m:=(hi+lo)*.5
				var p:=_jet_trace(s,m,c,jet,up,drag,maturity,true)
				if p.y>p.z: lo=m
				else: hi=m
			end=(hi+lo)*.5
			impact=_jet_trace(s,end,c,jet,up,drag,maturity,true)
			clipped=true
			break
		# Keep this exact projection if there is no earlier re-impact. It is the
		# same point used for the optical mesh, rider, camera and water intervals.
		s.inner[j]=Vector3(s.x,q.y,q.x)
		s.inner_contact[j]=Vector2(q.y-q.z,q.z)
		s.velocities[j]=Vector3(0.0,up-_gravity*age,q.w)
		prior=age
	var returns:=clipped and had_air and up-_gravity*end<-.12
	var contact_slope:=0.0
	var contact_depth:=0.0
	var mixing:=clampf(.065+1.5*sqrt(2.0*_kinematic_viscosity*end),.065,.42)
	if returns:
		contact_slope=(_elevation(s.x,impact.x+.18)-_elevation(s.x,impact.x-.18))/.36
		contact_depth=_sample(s.x,impact.x).z
		_touchdown(s,impact,Vector3(0.0,up-_gravity*end,impact.w),contact_depth,contact_slope,end,dt)
	else:
		_mark_dry(s,dt)
	var normal_y:=1.0/sqrt(1.0+contact_slope*contact_slope)
	s.low_z=s.z; s.high_z=s.z
	s.inner[0]=Vector3(s.x,s.y,s.z)
	s.inner_contact[0]=Vector2(0.0,s.y)
	s.velocities[0]=Vector3(0.0,up,jet)
	for j in STRIDE:
		var q:=float(j)/PARTS
		if clipped and j>0:
			# Keep the entire rider-height arc untouched; sample the last quarter
			# more densely only when it actually enters the receiving liquid.
			var u:=q
			if returns and q>.75:u=1.0-.25*pow((1.0-q)/.25,1.65)
			var age:=end*u
			var p:=impact if j==PARTS else _jet_trace(s,age,c,jet,up,drag,maturity,true)
			s.inner[j]=Vector3(s.x,p.y,p.x)
			s.inner_contact[j]=Vector2(p.y-p.z,p.z)
			s.velocities[j]=Vector3(0.0,up-_gravity*age,p.w)
		var v:=s.velocities[j]
		var normal:=Vector3(0.0,v.z-c,-v.y).normalized()
		var thickness:=s.strength*smoothstep(.0,.24,q)*lerpf(.18,.028,smoothstep(.55,1.0,q))
		var p:=s.inner[j]
		var measured:=s.inner_contact[j]
		var tracing_contact:=returns and v.y<-.12 and measured.x<.61
		var data:=NO_CONTACT
		if j==0:
			data=Vector2(0.0,s.weld_depth)
		elif j==PARTS and returns:
			# The sheet joins the volume a few mm underneath; never leave an
			# exposed strip of cap hovering over the receiving liquid.
			p.y=impact.z-TOUCH_BURIED
			data=Vector2(-TOUCH_BURIED,contact_depth)
		elif measured.x<.90:
			# Shallow collapsing film can be wet even before the geometric tip
			# lands. Use the actual signed distance wherever optics can bond;
			# q does not indicate distance to the receiving water.
			data=_water_distance(p,measured.y)
		if tracing_contact:
			var distance:=data.x*normal_y
			var detached:=smoothstep(0.0,mixing,distance)
			thickness*=detached
			# A plunging film becomes tangent to the bulk inside the viscous
			# mixing length instead of cutting off the last slope like a blade.
			# It leaves the detached arc and the measured incident impulse alone.
			if j<PARTS and detached<1.0:
				var gap:=lerpf(-TOUCH_BURIED,data.x,detached)
				p.y+=gap-data.x
				data.x=gap
		s.inner[j]=p
		s.outer[j]=p+normal*thickness
		s.inner_contact[j]=data
		s.outer_contact[j]=_water_distance(s.outer[j]) if measured.x<1.17 and thickness>.001 else data
		s.low_z=minf(s.low_z,minf(s.inner[j].z,s.outer[j].z))
		s.high_z=maxf(s.high_z,maxf(s.inner[j].z,s.outer[j].z))

func _mark_dry(s:Section,dt:float)->void:
	s.dry_time+=dt
	if s.dry_time>.14:s.touched=false

func _water_distance(p:Vector3,known_surface:float=NAN)->Vector2:
	if not is_finite(known_surface) and _surface_contact.is_valid():
		return _surface_contact.call(p)
	if _bed_at.is_valid():
		var surface:=known_surface if is_finite(known_surface) else _elevation(p.x,p.z)
		return Vector2(p.y-surface,maxf(0.0,surface-float(_bed_at.call(p.x,p.z))))
	var water:=_sample(p.x,p.z)
	return Vector2(p.y-water.x,water.z)

func _touchdown(s:Section,impact:Vector4,velocity:Vector3,depth:float,slope:float,age:float,dt:float)->void:
	s.dry_time=0.0
	if s.touched or depth<.018:return
	var point:=Vector3(s.x,impact.z,impact.x)
	var ground_flow:Vector3
	if _bulk_velocity.is_valid():
		ground_flow=_bulk_velocity.call(s.x,impact.x,_time)
	else:
		var water:=_sample(s.x,impact.x)
		ground_flow=Vector3(0.0,slope*water.y,water.y)
	var normal:=Vector3(0.0,1.0,-slope).normalized()
	var incident:=maxf(0.0,-(velocity-ground_flow).dot(normal))
	if incident<.16:return
	var film:=.033+.042*s.strength
	var volume:=film*_spacing*dt*incident
	var impulse:=minf(_density*volume*incident,_density*.115*_gravity*s.height*_spacing*dt)
	if impulse<.08:return
	var radius:=maxf(.23,.5*_spacing)+2.0*sqrt(_kinematic_viscosity*age)
	s.touched=true
	reentry.emit(point,velocity,radius,impulse,age)

## (z, y, physical face elevation for re-impact, fluid velocity z). An
## immature jet has to read the face for its shape anyway: reuse the same
## read when looking for impact, not two samples of identical water/epoch.
func _jet_trace(s:Section,age:float,c:float,jet:float,up:float,drag:float,maturity:float,probe_face:bool)->Vector4:
	var decay:=exp(-drag*age)
	var front:=jet*(1.0-decay)/drag-c*age
	var z:=s.z+front*maturity
	var y:=s.y+up*age-.5*_gravity*age*age
	var base:=_elevation(s.x,z) if maturity<1.0 or probe_face else 0.0
	if maturity<1.0:
		y=lerpf(base-(1.0-maturity)*BURIED*smoothstep(.0,.13,age),y,maturity)
	return Vector4(z,y,base,jet*decay)

func _build_topology(rows:int) -> void:
	var half:=rows*STRIDE
	if _v.size()==half*2:return
	_indices.clear()
	_v.resize(half*2)
	_n.resize(half*2)
	_uv.resize(half*2)
	_uv2.resize(half*2)
	_colors.resize(half*2)
	for row in range(rows-1):
		for j in range(PARTS):
			var a:=row*STRIDE+j
			var b:=a+STRIDE
			_indices.append_array(PackedInt32Array([a,a+1,b,a+1,b+1,b,a+half,b+half,a+half+1,a+half+1,b+half,b+half+1]))
		var lip:=row*STRIDE+PARTS
		_indices.append_array(PackedInt32Array([lip,lip+half,lip+STRIDE,lip+STRIDE,lip+half,lip+half+STRIDE]))

func _write_mesh(first:int,last:int) -> void:
	var rows:=last-first+1
	_build_topology(rows)
	var half:=rows*STRIDE
	for row in range(first,last+1):
		var s:=_sections[row]
		var prev:=_sections[maxi(0,row-1)]
		var next:=_sections[mini(row+1,_sections.size()-1)]
		# Shading only: at the weld the bulk and outer jet are the same liquid.
		# Keep this normal close to its measured face, with a short local blend
		# towards the true curvature. Positions and collision use raw geometry.
		var heel:=Vector3.UP
		if s.strength>ACTIVE:
			var dz:=(_elevation(s.x,s.z+.20)-_elevation(s.x,s.z-.20))/.40
			var dx:=((next.y-prev.y)-dz*(next.z-prev.z))/maxf(_spacing,next.x-prev.x)
			heel=Vector3(-clampf(dx,-3.0,3.0),1.0,-dz).normalized()
		for j in STRIDE:
			var a:=(row-first)*STRIDE+j
			var norm:Vector3=(s.inner[mini(PARTS,j+1)]-s.inner[maxi(0,j-1)]).cross(next.inner[j]-prev.inner[j]).normalized()
			if norm.length_squared()<.5: norm=Vector3.UP
			_v[a]=s.inner[j];_v[a+half]=s.outer[j]
			var q:=float(j)/PARTS
			var lighting_normal:=heel.slerp(norm,smoothstep(.0,.21,q)) if q<.21 and s.strength>ACTIVE else norm
			_n[a]=-lighting_normal;_n[a+half]=lighting_normal
			if plunge and s.strength>ACTIVE:
				var arc := s.outer[mini(PARTS,j+1)]-s.outer[maxi(0,j-1)]
				var outside := arc.cross(next.outer[j]-prev.outer[j]).normalized()
				if outside.length_squared()>.5: _n[a+half]=outside
			var foam:=s.strength*s.foam*(.06+.88*smoothstep(.55,1.0,q))
			_colors[a]=Color(foam,s.strength,q,.25)
			_colors[a+half]=Color(minf(1.0,foam*1.16),s.strength,q,1.0)
			_uv[a]=s.inner_contact[j];_uv[a+half]=s.outer_contact[j]
			_uv2[a]=Vector2(s.inner[j].distance_to(s.outer[j]),s.velocities[j].z);_uv2[a+half]=_uv2[a]
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=_v
	arrays[Mesh.ARRAY_NORMAL]=_n
	arrays[Mesh.ARRAY_COLOR]=_colors
	arrays[Mesh.ARRAY_TEX_UV]=_uv
	arrays[Mesh.ARRAY_TEX_UV2]=_uv2
	arrays[Mesh.ARRAY_INDEX]=_indices
	_crest_mesh.clear_surfaces()
	_crest_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)

func _coordinate(x:float)->float:
	return clampf((x-_sections[0].x)/_spacing,0.0,float(_sections.size()-1))

func breaker_strength(x:float)->float:
	if _sections.size()<2 or x<_sections[0].x or x>_sections[-1].x:return 0.0
	var across:=_coordinate(x)
	var i:=mini(_sections.size()-2,floori(across))
	return lerpf(_sections[i].strength,_sections[i+1].strength,across-i)

func breaker_point(x:float,q:float)->Vector3:
	return _interpolate(x,q,false)

func breaker_velocity(x:float,q:float)->Vector3:
	return _interpolate(x,q,true)

func _interpolate(x:float,q:float,velocity:bool)->Vector3:
	if _sections.size()<2:return Vector3.ZERO
	var a:=_coordinate(x)
	var i:=mini(_sections.size()-2,floori(a))
	var b:=clampf(q,0.0,1.0)*PARTS
	var j:=mini(PARTS-1,floori(b))
	var first:=_sections[i].velocities if velocity else _sections[i].inner
	var last:=_sections[i+1].velocities if velocity else _sections[i+1].inner
	return first[j].lerp(first[j+1],b-j).lerp(last[j].lerp(last[j+1],b-j),a-i)

## A vertical line meets the actual triangles, not a heightfield pretending to
## be a barrel. Slice each pair of triangles at this X, retaining the diagonal.
func _crossings(x:float,z:float)->Array[EdgeHit]:
	var hits:Array[EdgeHit]=[]
	if breaker_strength(x)<ACTIVE:return hits
	var along:=_coordinate(x)
	var i:=mini(_sections.size()-2,floori(along))
	var f:=along-i
	var a:=_sections[i]
	var b:=_sections[i+1]
	if z<minf(a.low_z,b.low_z) or z>maxf(a.high_z,b.high_z):return hits
	_slice_side(hits,a.inner,b.inner,a.velocities,b.velocities,f,z,-1.0)
	_slice_side(hits,a.outer,b.outer,a.velocities,b.velocities,f,z,1.0)
	var velocity:=a.velocities[PARTS].lerp(b.velocities[PARTS],f)
	var p:=a.inner[PARTS]
	var q:=b.inner[PARTS]
	var r:=a.outer[PARTS]
	var s:=b.outer[PARTS]
	var seam:=r.lerp(q,f)
	_hit(hits,p.lerp(q,f),seam,velocity,velocity,z,(q-p).cross(r-p))
	_hit(hits,seam,r.lerp(s,f),velocity,velocity,z,(q-r).cross(s-r))

	hits.sort_custom(func(c:EdgeHit,d:EdgeHit)->bool:return c.y<d.y)
	return hits

static func _slice_side(hits:Array[EdgeHit],a:PackedVector3Array,b:PackedVector3Array,
		velocity_a:PackedVector3Array,velocity_b:PackedVector3Array,f:float,z:float,sign_n:float)->void:
	var first:=a[0].lerp(b[0],f)
	for j in range(PARTS):
		var aa:=a[j+1]
		var bb:=b[j]
		var seam:=aa.lerp(bb,f)
		var last:=aa.lerp(b[j+1],f)
		if (first.z>z)!=(seam.z>z):
			var normal:=(aa-a[j]).cross(bb-a[j])*sign_n
			_hit(hits,first,seam,velocity_a[j].lerp(velocity_b[j],f),velocity_a[j+1].lerp(velocity_b[j],f),z,normal)
		if (seam.z>z)!=(last.z>z):
			var normal:=(b[j+1]-aa).cross(bb-aa)*sign_n
			_hit(hits,seam,last,velocity_a[j+1].lerp(velocity_b[j],f),velocity_a[j+1].lerp(velocity_b[j+1],f),z,normal)
		first=last

static func _hit(out:Array[EdgeHit],a:Vector3,b:Vector3,va:Vector3,vb:Vector3,z:float,normal:Vector3)->void:
	if (a.z>z)==(b.z>z): return
	var w:=(z-a.z)/(b.z-a.z)
	var h:=EdgeHit.new()
	h.y=lerpf(a.y,b.y,w)
	h.velocity=va.lerp(vb,w)
	h.normal=normal.normalized()
	out.append(h)

func roof_at(x:float,z:float,_sample_time:float=0.0)->float:
	if not _face_at.is_valid():return INF
	var y:=_sample(x,z).x
	var hits:=_crossings(x,z)
	for i in range(0,hits.size()-1,2):
		if hits[i].y>=y+.055 and hits[i+1].y-hits[i].y>.002:return hits[i].y
	return INF

func tube_clearance(x:float,z:float,_sample_time:float=0.0)->float:
	var roof:=roof_at(x,z)
	return 0.0 if roof==INF else roof-_sample(x,z).x

func tube_amount(p:Vector3,_sample_time:float=0.0)->float:
	var roof:=roof_at(p.x,p.z)
	if roof==INF or p.y>=roof or p.y<_sample(p.x,p.z).x-.05:return 0.0
	return breaker_strength(p.x)*smoothstep(.9,2.15,roof-_sample(p.x,p.z).x)

## Vertical intervals of liquid at the current stage clock; never fill air
## from the face to an overhang. Historical t must be supplied by the stage.
func fluid_segments(p:Vector3,_sample_time:float)->Array[Dictionary]:
	var liquid: Array[Dictionary]=[]
	if not _face_at.is_valid(): return liquid
	var base:=_sample(p.x,p.z)
	if base.z>.005:
		var normal:Vector3
		if _bulk_normal.is_valid():
			normal=_bulk_normal.call(p.x,p.z,_time)
		else:
			var dx:=_sample(p.x-.18,p.z).x-_sample(p.x+.18,p.z).x
			var dz:=_sample(p.x,p.z-.18).x-_sample(p.x,p.z+.18).x
			normal=Vector3(dx,.36,dz).normalized()
		var velocity:Vector3=_bulk_velocity.call(p.x,p.z,_time) if _bulk_velocity.is_valid() else Vector3(0.0,0.0,base.y)
		liquid.append({"is_bulk":true,"bottom_y":base.w,"top_y":base.x,"normal":normal,"velocity":velocity})
	var hits:=_crossings(p.x,p.z)
	for i in range(0,hits.size()-1,2):
		var lo:=maxf(base.x,hits[i].y)
		var hi:=hits[i+1]
		if hi.y-lo>.002:
			liquid.append({"is_bulk":false,"bottom_y":lo,"top_y":hi.y,"normal":hi.normal,"velocity":hi.velocity})
	return liquid

func shell_contact(p:Vector3,sample_time:float,radius:float=.16)->bool:
	# Every queried X offset reaches at most two adjacent section pairs.
	# Reject a whole row of Z samples only when its complete span is
	# outside the exact pair bounds already used by _crossings.
	if _sections.size()<2 or p.x<_sections[0].x or p.x>_sections[-1].x:return false
	var along := _coordinate(p.x)
	var row := mini(_sections.size()-2,floori(along))
	var a := _sections[row]
	var b := _sections[row+1]
	if lerpf(a.strength,b.strength,along-row)<ACTIVE:return false
	# The original advected crest frame and contact radius are unchanged.
	var lead := clampf(sample_time-_time,0.0,0.9)
	if lead > 0.0:
		p.z -= maxf(0.0,lerpf(a.c,b.c,along-row))*lead
	var zreach := .73*radius
	var zmin := p.z-absf(zreach)
	var zmax := p.z+absf(zreach)
	var r2 := radius*radius
	for dx in [0.0,-.55*radius,.55*radius]:
		var x: float = p.x+dx
		var pair := row
		if dx != 0.0:
			if x<_sections[0].x or x>_sections[-1].x:continue
			pair = mini(_sections.size()-2,floori(_coordinate(x)))
		var lo := minf(_sections[pair].low_z,_sections[pair+1].low_z)
		var hi := maxf(_sections[pair].high_z,_sections[pair+1].high_z)
		if zmin>hi or zmax<lo:continue
		for dz in [0.0,-zreach,zreach]:
			var z: float = p.z+dz
			if z<lo or z>hi:continue
			var allowance:=sqrt(maxf(.0,r2-dx*dx-dz*dz))+.003
			var hits:=_crossings(x,z)
			for i in range(0,hits.size()-1,2):
				if p.y>=hits[i].y-allowance and p.y<=hits[i+1].y+allowance:return true
	return false
