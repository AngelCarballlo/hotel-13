extends RefCounted
## Local reconstruction of a plunging breaker. +Z runs shoreward. All queries
## use the same phase, including the previous tick for material velocity.
const SPEED := 3.35
# The first packet is a forgiving lesson. Outgoing Atlantic sets have both
# longer wavelengths and faster phase speeds; they do not stack on the tutorial.
const OPENING_SPACING := SPEED*16.0
const TRAIN_SPEED_RATIO := 2.20
const PERIOD := 9.5
const LENGTH := SPEED*TRAIN_SPEED_RATIO*PERIOD
const SHORE := -2.0
const LARGE_EVERY := 10
var origin := 0.0
## Crested sets over the whole sea, not only around the reef. Off by default so
## the reef reference model (and its recorded traces) stays unchanged.
var whole_sea := false
const OPEN_EDGE := Vector2(-520.0,-420.0)

func _pocket(x:float) -> float:
	var reef := smoothstep(-38.0,-17.0,x)*(1.0-smoothstep(3.0,23.0,x))
	return maxf(reef,_peaks(x)) if whole_sea else reef

# A peak every 76 m along the beach, leaving the reef peak as it was.
func _peaks(x:float) -> float:
	var core := smoothstep(-58.0,-38.0,x)*(1.0-smoothstep(23.0,43.0,x))
	var peak := smoothstep(.05,.95,.5+.5*cos(TAU*(x+7.5)/76.0))
	return lerpf(.3,.95,peak)*(1.0-core)

func _travel(t:float) -> float:
	var elapsed := t-origin
	return elapsed*SPEED + 2.4*sin(elapsed*TAU/48.0)

func _speed(t:float) -> float:
	return SPEED + 2.4*TAU/48.0*cos((t-origin)*TAU/48.0)

func _opening_scale(t:float,z:float) -> float:
	var packet_time := t-origin-z/SPEED
	var group := .5+.5*cos(TAU*packet_time/80.0)
	return lerpf(.52,1.12,smoothstep(.12,.82,group))*(1.0+.12*sin(TAU*packet_time/48.0))

# All reconstructed channels use the same immutable packet number, including
# troughs, lips and instantaneous fluid velocities (no phase re-seeding).
func _train_lead(head:float) -> float:
	return -39.0+(head+23.3)*TRAIN_SPEED_RATIO

func _active_id(head:float) -> int:
	if head<SHORE: return ceili((head-SHORE)/OPENING_SPACING)
	return maxi(1,ceili((_train_lead(head)-SHORE)/LENGTH))

func _centre(head:float,id:int) -> float:
	return head-id*OPENING_SPACING if id<=0 else _train_lead(head)-id*LENGTH

func _is_giant(id:int) -> bool:
	return id>0 and id%LARGE_EVERY==3

func _scale(t:float,centre:float,id:int) -> float:
	if id<=0: return _opening_scale(t,centre)
	var deep:=5.2+.22*sin(id*2.17) if _is_giant(id) else 2.32+.09*sin(id*2.17)
	# Behind the sandbank the depth-limited bore loses pressure head
	# approaching the swash; its roof and bulk dissipate together.
	var shoreward:=smoothstep(-36.,-11.,centre) if whole_sea else 0.
	return deep*(1.-.44*shoreward)

func _stretch(id:int) -> float:
	return 1.0 if id<=0 else (3.85 if _is_giant(id) else 2.25)

func packet_id(x:float,t:float,offset:=0) -> int:
	return _active_id(_lead(x,t,_pocket(x)))+offset

func crest(x:float,t:float,offset:=0) -> float:
	var head := _lead(x,t,_pocket(x))
	return _centre(head,_active_id(head)+offset)

func crest_velocity(x:float,t:float,offset:=0) -> float:
	var id:=packet_id(x,t,offset)
	return _speed(t)*(TRAIN_SPEED_RATIO if id>0 else 1.0)

# Same nearest packet used for buoyancy, including the boundary between the
# slower opening wave and the faster recurring train.
static func _nearest_packet(z:float,head:float,next_z:float,divide:float) -> int:
	return 1+maxi(0,roundi((next_z-z)/LENGTH)) if z<divide else mini(0,roundi((head-z)/OPENING_SPACING))

func local_crest(x:float,z:float,t:float) -> Vector3:
	var head:=_lead(x,t,_pocket(x))
	var next_z:=_train_lead(head)-LENGTH
	var id:=_nearest_packet(z,head,next_z,(head+next_z)*.5)
	return Vector3(_centre(head,id),_speed(t)*(TRAIN_SPEED_RATIO if id>0 else 1.0),id)

func crest_scale(x:float,t:float,offset:=0) -> float:
	var head := _lead(x,t,_pocket(x))
	var id := _active_id(head)+offset
	return _scale(t,_centre(head,id),id)

const PEAK_X := -7.0
const BANK_K := TAU/76.0
const BOW := 2.45

# For a propagating front z=c(x,t), its horizontal normal is (-dc/dx,1).
func _across(x:float,id:int) -> float:
	return (.025+BOW*BANK_K*sin(BANK_K*(x-PEAK_X)))*(TRAIN_SPEED_RATIO if id>0 else 1.)

func across_at(x:float,z:float,t:float) -> float:
	var col:=_column(x,t)
	return _across(x,_nearest_packet(z,col.lead_z,col.next_z,col.divide))*weight_at(z)

func _lead(x:float,t:float,pocket:float) -> float:
	# Shoreward at the peak, trailing at the shoulders: a finite swell packet
	# meets the reef at an angle instead of an unbounded line of equal phase.
	if whole_sea:
		# Refraction advances the peak and bends the front continuously into
		# its two shoulders; the wavelength is the existing sandbank spacing.
		return _travel(t)-.025*x-BOW*(1.-cos(BANK_K*(x-PEAK_X)))-57.0
	return _travel(t)-.085*x+.45*sin(.21*x)-4.2*(1.0-pocket)-57.0

# Stagger the release along the bank. Adjacent slices are in different
# stages of the same event, even when the deep-water crest is almost straight.
func age(x:float,z0:float,id:=0) -> float:
	if whole_sea and id>0:
		# The centre touches the reef first. Rounded waiting distance gives
		# a single continuous ridge and two independently travelling mouths.
		var lateral:=x-PEAK_X
		var distance:=sqrt(lateral*lateral+9.)-3.
		var onset:=-60. if _is_giant(id) else -39.
		return (z0-onset-minf(distance,28.)*.78)/(SPEED*TRAIN_SPEED_RATIO)
	var grade := tanh(x*.078)
	if id>0:
		# A larger swell feels the bottom earlier: launch its lip offshore
		# so it lands in deep water, not on the beach beyond the swash.
		var reef := -60.0 if _is_giant(id) else -39.0
		var peel := 9.5 if _is_giant(id) else 5.0
		return (z0-(reef+peel*grade+.45*sin(.19*x)))/(SPEED*TRAIN_SPEED_RATIO)
	return (z0-(-23.3+8.2*grade+.32*sin(.19*x)))/SPEED

class Column:
	var stamp:=INF
	var origin_stamp:=INF
	var pocket:=0.0
	var lead_z:=0.0
	var speed:=0.0
	var next_z:=0.0
	var divide:=0.0
	var sample_id:=2147483647
	var centre:=0.0
	var left:=0.0
	var right:=0.0
	var stretch:=1.0
	var pitch:=0.0
	var height:=0.0
	var width:=0.0
	var back_width:=42.0
	var taper:=2.0
	var trough:=0.0
	var has_roller:=false
	var roller_z:=0.0
	var roller_width:=1.0
	var roller_height:=0.0

	func level_at(z:float) -> float:
		var d := (z-centre)/stretch
		# A broad back, rounded shoulder, accelerating drop and tangent toe.
		var h := 0.0
		if d<0.0:
			h = exp(-d*d/back_width)
		else:
			var u := clampf(d/width,0.0,1.0)
			# Cosine shoulder has zero slope at crest and toe. Warp the phase
			# to steepen the upper face without introducing a sharp wall.
			var phase := u + 0.82*pitch*u*(1.0-u)
			h = 0.5+0.5*cos(PI*phase)
		var level := height*h - trough*exp(-pow((d-3.0)/6.0,2))
		# When the lip catches the trough it pushes up a broad travelling
		# roller. This is part of the same navigable surface, not a row of
		# overlay particles. The pulse spreads, loses height and runs ashore.
		if has_roller and d>2.0 and d<13.0:
			var r := (d-roller_z)/roller_width
			level+=roller_height*exp(-r*r)
		# At the divide between packets both asymmetric tails ease to flat
		# with zero slope. This keeps normals and material velocity continuous.
		var edge:=minf(z-left,right-z)
		if edge<taper: level*=smoothstep(0.0,taper,edge)
		return level

# Retain fixed mesh and sheet columns; a moving board cannot grow the
# dictionary indefinitely. New keys after the cap reuse a scratch record.
const MAX_COLUMNS := 512
var _columns:Dictionary[float,Column]={}
var _last_x:=INF
var _scratch:=Column.new()
var _last:=_scratch

static func face_weight(z: float) -> float:
	return smoothstep(-145.0,-120.0,z)*(1.0-smoothstep(-10.0,-3.0,z))

func weight_at(z: float) -> float:
	if not whole_sea: return face_weight(z)
	return smoothstep(OPEN_EDGE.x,OPEN_EDGE.y,z)*(1.0-smoothstep(-10.0,-3.0,z))


func face(x:float,z:float,t:float,background:float,current:float, weight := -1.0,
		height_only := false) -> Vector2:
	if weight < 0.0:
		weight = weight_at(z)
	if weight<=0.0: return Vector2(background,current)
	var col:=_column(x,t)
	var id:=_nearest_packet(z,col.lead_z,col.next_z,col.divide)
	if col.sample_id!=id: _prepare_packet(col,x,t,id)
	var level:=col.level_at(z)
	var y := lerpf(background,level,.94*weight)
	if height_only:
		return Vector2(y,0.0)
	var phase_speed := col.speed*(TRAIN_SPEED_RATIO if id>0 else 1.0)
	var drift := phase_speed*level/(maxf(2.4,-.17*z)+maxf(level,0.0))
	return Vector2(y,lerpf(current,drift,.94*weight))

func _column(x:float,t:float) -> Column:
	if x!=_last_x:
		_last_x=x
		_last=_columns.get(x)
		if _last==null:
			if _columns.size()<MAX_COLUMNS:
				_last=Column.new()
				_columns[x]=_last
			else:
				_last=_scratch
				_last.stamp=INF
	var col:=_last
	if t!=col.stamp or origin!=col.origin_stamp:
		col.stamp=t
		col.origin_stamp=origin
		col.pocket=_pocket(x)
		col.lead_z=_lead(x,t,col.pocket)
		col.speed=_speed(t)
		col.next_z=_train_lead(col.lead_z)-LENGTH
		col.divide=(col.lead_z+col.next_z)*.5
		col.sample_id=2147483647
	return col

func _prepare_packet(col:Column,x:float,t:float,id:int) -> void:
	col.sample_id=id
	# Giant groundswells span a longer bank than the short first peak:
	# a long shoulder feeds the moving pocket instead of forming a cone.
	var pocket := smoothstep(-66.0,-29.0,x)*(1.0-smoothstep(7.0,41.0,x)) if _is_giant(id) else col.pocket
	if whole_sea: pocket = maxf(pocket,_peaks(x))
	var centre:=_centre(col.lead_z,id)
	col.centre=centre
	col.stretch=_stretch(id)*(lerpf(.58,1.0,pocket) if id>0 else 1.0)
	col.left=col.divide if id==0 else centre-.5*(OPENING_SPACING if id<0 else LENGTH)
	col.right=col.divide if id==1 else centre+.5*(OPENING_SPACING if id<=0 else LENGTH)
	var wave_age:=age(x,centre,id)
	var growth:=(smoothstep(-48.0,-28.0,centre) if id<=0 else smoothstep(-108.0,-50.0,centre))*pocket
	# Out at sea there is no reef to stand the swell up: keep a crest anyway.
	if whole_sea: growth = maxf(growth,.5*pocket)
	var scale:=_scale(t,centre,id)
	var set_strength:=smoothstep(.48,.88,scale)
	col.pitch=smoothstep(-1.9,.45,wave_age)*pocket*set_strength
	var spent:=smoothstep(2.18,3.75,wave_age)*pocket
	var shoulder_swell:=.95*(1.0-pocket)*smoothstep(-38.0,-20.0,centre)
	if id>0:
		# Outside the jet the same set travels as a rounded, open shoulder.
		shoulder_swell=(1.0-pocket)*(1.55+1.25*smoothstep(-98.0,-48.0,centre))*(.90+.10*sin(.045*x))
		scale=lerpf(minf(2.0 if _is_giant(id) else 1.65,scale),scale,pocket)
	col.height=(1.05+3.95*growth+shoulder_swell)*(1.0-.76*spent)*scale
	col.width=lerpf(11.0,6.6,col.pitch)+spent*4.0
	if whole_sea: col.width = minf(col.width,8.0+spent*4.0)
	col.back_width=lerpf(42.0,31.0,col.pitch)
	col.taper=2.0*col.stretch
	col.trough=.46*growth*col.stretch
	var after := wave_age-1.92
	col.has_roller=wave_age>1.92 and wave_age<4.6 and pocket>.02
	if col.has_roller:
		col.roller_z=5.1+1.50*after
		col.roller_width=.82+.55*after
		col.roller_height=.53*pocket*smoothstep(.0,.42,after)*(1.0-smoothstep(.64,2.68,after))*col.stretch

## Atlas rows are visited in order; one prepared packet serves every texel
## up to the next packet boundary, identified exactly as for board contacts.
func render_column_into(x:float,t:float, zs:PackedFloat64Array, weights:PackedFloat64Array,
		background:PackedFloat64Array,beds:PackedFloat64Array,output:PackedVector2Array,
		k:int,stride:int) -> void:
	var col:=_column(x,t)
	for iz in zs.size():
		var z:=zs[iz]
		var water:=background[k]
		var w:=weights[iz]
		if w>0.0:
			var id:=_nearest_packet(z,col.lead_z,col.next_z,col.divide)
			if id!=col.sample_id: _prepare_packet(col,x,t,id)
			water=lerpf(water,col.level_at(z),.94*w)
		# face() returns a float32 Vector2 before the physical depth clamp.
		water=Vector2(water,0.0).x
		var b:=beds[k]
		var depth:=maxf(0.0,water-b)
		output[k]=Vector2(b+depth,depth)
		k+=stride

func roll(sheet,s,dt:float,t:float) -> void:
	var x:float = s.x
	var head:=_lead(x,t,_pocket(x))
	var id:=_active_id(head)
	var crest_z := _centre(head,id)
	var crest_y:float = sheet._elevation(x,crest_z)
	var c := _speed(t)*(TRAIN_SPEED_RATIO if id>0 else 1.0)
	s.z = crest_z
	s.y = crest_y
	s.c = c
	var a := age(x,crest_z,id)
	# The bank ends in a spilling shoulder. Roll back the angle first,
	# leaving a lateral exit instead of sealing it with a cross-wall.
	var giant := _is_giant(id)
	# Scale the shoulder along the crest as well as across it. A giant
	# jet narrowing over the little-wave 2 m contact band folded several
	# metres of airborne edge into a single lateral mesh cell.
	var bank := (smoothstep(-35.,-15.,x)*(1.-smoothstep(-1.,20.,x))) if giant else (smoothstep(-30.,-17.,x)*(1.-smoothstep(7.5,14.,x)))
	var scale := _scale(t,crest_z,id)
	var widen := _stretch(id)
	var joint := 1.0 if id<=0 else scale/1.12
	var set_strength := smoothstep(0.48,0.88,scale)
	var rise := smoothstep(-0.25,1.15,a)*smoothstep(0.0,.90,bank)*set_strength
	# On the shallow pocket a crest can throw a detached sheet. Across
	# the deeper shoulder the same crest spills down the receiving face;
	# it cannot support a thin hanging canopy in mid-air at half strength.
	var detached_fraction := smoothstep(.16 if giant else .43,.88,bank)
	var decay := smoothstep(2.18,3.55,a)
	var open:float = rise*s.edge_weight
	s.strength = open*(1.0-decay)
	s.height = 5.0*open*scale
	if open<=sheet.ACTIVE or a>3.9:
		s.foam = 0.0
		sheet._curve(s,dt)
		return
	# Elliptic roll starts submerged in the steep shoulder. Its inner
	# tangent turns continuously from climbing to horizontal to falling.
	# The lip throws forward while the face is still climbing, then folds
	# beyond vertical. Do not wait until touchdown to form the hollow.
	var curl := smoothstep(-0.12,1.85,a)*bank
	var angle := lerpf(.20,4.14 if giant else 3.81,curl)
	var barrel_width := lerpf(1.65,3.52 if giant else 2.95,curl)*widen
	var barrel_height := lerpf(1.45,2.26 if giant else 2.55,curl)*scale
	# Sink the attachment into the falling face and throw it out from below
	# the crest. Scaling a little-wave crown above a giant made a separate dome.
	var root_drop := (1.78 if giant else 1.16)*joint
	var cross:=_across(x,id) if whole_sea else 0.0
	var direction:=Vector3(cross,0.,1.).normalized()
	var fall := maxf(0.0,a-lerpf(1.95,1.58,bank))*bank
	var drop := 4.905*fall*fall
	var wet := false
	var previous_gap := 0.0
	var previous_z := 0.0
	var entrainment := 0.0
	var heel_fraction:=.16 if giant else .30
	var joint_root := sqrt(joint)
	var parts:int = sheet.PARTS
	var bed:Callable = sheet._bed_at
	# Hold one packed-array handle per section; do not dispatch a dynamic
	# property setter (and array detach) once per vertex for each channel.
	var inner: PackedVector3Array = s.inner
	var outer_points: PackedVector3Array = s.outer
	var inner_contact: PackedVector2Array = s.inner_contact
	var outer_contact: PackedVector2Array = s.outer_contact
	var velocities: PackedVector3Array = s.velocities
	var low_z := INF
	var high_z := -INF
	for j in range(sheet.STRIDE):
		var q:float = float(j)/parts
		# First six segments of the inner skin travels under the face to its
		# attachment. A single heel chord used to span four metres, exposing
		# diagonal triangles where the rendered face crossed that chord.
		var heel_u := clampf(q/heel_fraction,0.,1.)
		var arc_u := maxf(0.,(q-heel_fraction)/(1.-heel_fraction))
		# Spend the existing vertices on the tighter turning collar; the
		# remaining length is the comparatively straight falling jet.
		var arc_param:=arc_u+.049*sin(arc_u*TAU) if giant else arc_u
		var b := lerpf(-.36,angle,arc_param)
		var sin_b := sin(b)
		var cos_b := cos(b)
		var z:float = crest_z+open*lerpf(-1.85*widen,(barrel_width+0.94*widen)-barrel_width*cos_b,smoothstep(.0,1.0,heel_u))
		var floor_y:float = sheet._elevation(x,z)
		var y:float = crest_y+open*(-root_drop+barrel_height*sin_b)-drop*arc_u*arc_u*arc_u
		if q<heel_fraction:
			y=lerpf(floor_y-.14,y,smoothstep(.60,1.0,heel_u))
		var gap := y-floor_y
		# Only the accelerating lip approaching the water entrains air.
		# The crest's root and the rising shoulder cannot produce this foam.
		if q>.72 and b>1.75:
			var descent := 9.81*fall*q*q-2.1*cos_b
			var dry_jet := smoothstep(-.44,-.06,gap)
			var near_contact := 1.0-smoothstep(.30,2.2,gap)
			var rolled := smoothstep(1.75,2.7,b)
			var load := lerpf(.55*rolled,1.0,near_contact)*smoothstep(.85,3.5,descent)
			entrainment=maxf(entrainment,dry_jet*load)
		var impact := gap<=0.0 and b>2.0 and fall>.15
		if impact and not wet and s.strength>sheet.ACTIVE:
			var v := direction*(c+1.6*sin_b)+Vector3.DOWN*9.81*fall
			# Locate the actual intersection, not the first submerged mesh
			# vertex: that used to make each splash jump by one full facet.
			var frac := clampf(previous_gap/maxf(.0001,previous_gap-gap),.0,1.)
			var hit_z := lerpf(previous_z,z,frac)
			var base:Vector4 = sheet._sample(x,hit_z)
			sheet._touchdown(s,Vector4(hit_z,base.x,base.x,0),v,base.z,0.0,fall,dt)
			sheet.breaking_sample.emit(Vector3(x,base.x,hit_z),direction*c,.5*1025.0*.07*v.y*v.y*dt)
			wet = true
		previous_gap=gap
		previous_z=z
		var detached := smoothstep(0.0,1.55 if giant else .38,gap)*(1.0-decay)*detached_fraction
		var p := Vector3(x,lerpf(floor_y-.08,y,detached),z)
		var tangent := Vector2(barrel_width*open*sin_b,barrel_height*open*cos_b-3.0*drop*arc_u*arc_u/(angle+.36)).normalized()
		var thickness := (.53-.36*q)*joint_root*detached*open*(1.0-.95*smoothstep(.90,1.0,q))
		var outer := p+Vector3(0,tangent.x,-tangent.y)*thickness
		# The back feeds the jet over a rounded shoulder. Extend the outer
		# skin into the swell so there is no second ridge behind the barrel.
		if b<PI*.5:
			var outer_b := lerpf(-.91,-.36,heel_u) if q<heel_fraction else b
			var u := clampf((outer_b+.91)/(.91+PI*.5),0.0,1.0)
			var back_z:float = crest_z+open*lerpf(-1.85*widen,barrel_width+.94*widen,u)
			var back_y:float = sheet._elevation(x,back_z)
			var crown:float = crest_y+open*(barrel_height-root_drop+(.53-.36*q)*joint_root)
			var top := lerpf(crest_y-.48*joint,crown,smoothstep(.0,1.0,u))-drop*arc_u*arc_u*arc_u
			outer.z = back_z
			outer.y = lerpf(back_y-.09,top,(1.0-decay)*detached_fraction*smoothstep(.0,.32,u)*smoothstep(.0,.72,open))
			# Join the two faces at the free edge as the shoulder tapers.
			var blend := smoothstep(.0,.45,angle-b)
			# The back feeds a thick root, not a solid wedge across the
			# overhead roof. As the jet turns away from the rising face it
			# becomes a sheet of the same local normal thickness as its tip.
			if whole_sea: blend*=1.0-smoothstep(-.25,.25,b)
			outer = (p+Vector3(0,tangent.x,-tangent.y)*thickness).lerp(outer,blend)
			if j==0: outer = p
		inner[j]=p
		outer_points[j]=outer
		inner_contact[j]=Vector2(p.y-floor_y,maxf(0.0,floor_y-bed.call(x,p.z)))
		outer_contact[j]=sheet._water_distance(outer)
		velocities[j]=direction*(c+2.5*sin_b)+Vector3.UP*(2.1*cos_b-9.81*fall*q*q)
		low_z=minf(low_z,minf(p.z,outer.z))
		high_z=maxf(high_z,maxf(p.z,outer.z))
	s.inner = inner
	s.outer = outer_points
	s.inner_contact = inner_contact
	s.outer_contact = outer_contact
	s.velocities = velocities
	s.low_z = low_z
	s.high_z = high_z
	# Carry trapped air briefly with this sheet; deposition remains _touchdown's job.
	s.foam=lerpf(s.foam,entrainment,1.0-exp(-(13.0 if entrainment>s.foam else 5.2)*dt))
	if not wet: sheet._mark_dry(s,dt)
