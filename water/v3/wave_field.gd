extends RefCounted
## Analytic A-frame swell in world metres. Public surface samples never return the tube roof.
## Geometry is mirrored in wave_math.gdshaderinc; no grid, texture upload or per-cell solver.
const PERIOD := 54.0
const SPEED := 5.1
const REEF := -22.0
const FIRST := -51.0
# PlaneMesh.subdivide_depth is one less than the number of longitudinal spans.
const LIP_SPANS := 15

# The right reef shoulder bends back out to sea rather than closing out on sand.
func _refract(x:float) -> float:
	var d:=maxf(0.,x)
	return .42*(d-5.*(1.-exp(-d/5.)))

# Successive headlands along the coast. Mirror the reef, with rounded turning
# points: a rider leaving the first shoulder meets another takeoff instead
# of riding off the end of one finite numerical bank.
func _reef(x:float) -> Vector2:
	var q:=fposmod(x+88.,352.)-88.
	var deriv:=1.
	if q>88.:
		q=176.-q
		deriv=-1.
	var a:=absf(q)-72.
	if a<=0.: return Vector2(q,deriv)
	var phase:=a*(PI/32.)
	return Vector2(signf(q)*(72.+sin(phase)*(32./PI)),deriv*cos(phase))

func _id(x: float,z: float,t: float) -> int:
	return _packet_id(_reef(x).x,z,t)

func _packet_id(x: float,z: float,t: float) -> int:
	return floori((z-FIRST-SPEED*t+0.52*(sqrt(x*x+49.0)-7.0)-.26*x+_refract(x))/PERIOD+0.5)

func _crest(x: float,t: float,id: int) -> Vector3:
	return _crest_at(_reef(x),t,id)

func _crest_at(geo:Vector2,t:float,id:int) -> Vector3:
	var x:=geo.x
	var bx := x-6.0*sin(2.15*id)
	var ax := sqrt(bx*bx+36.0)
	var ph := .047*x+1.6*id
	var c := FIRST+SPEED*t+id*PERIOD-.52*(ax-6.0)+.26*x+1.35*sin(ph)+.75*sin(1.37*id)-_refract(x)
	var a := (2.25 if posmod(id+3,7)==0 else 1.0)*(0.97+0.05*cos(id*2.4))
	return Vector3(c,a,geo.y*(-.52*bx/ax+.26+.06345*cos(ph)-.42*(1.-exp(-maxf(x,0.)/5.))))

func _bank_offset(q:float,id:int) -> float:
	return q-6.*sin(2.15*id)-7.*sin(1.7*id+.71)


const Bed = preload("res://water/v2/coast_bed.gd")

func _ramp(lo:float,hi:float,v:float) -> Vector2:
	var s:=clampf((v-lo)/(hi-lo),0.,1.)
	return Vector2(s*s*(3.-2.*s),6.*s*(1.-s)/(hi-lo))

func _floor_height(x:float,z:float) -> float:
	# Extend the floor just under the sand with the same slope at z=0.
	# Truncating the smooth maximum at h=0 or z=0 creates a tiny step
	# that can still throw off normals and fluid velocity in the swash.
	if z>=0.: return .0224*z-.24*z*z
	var bed:float=Bed.height(x,z)
	var layer:=maxf(0.,-bed)*.68
	var k:=maxf(0.,1.-absf(layer-1.05)/.18)
	return bed+minf(layer,1.05)-.045*k*k

# (h, dh/dx, dh/dz, dh/dt). All probes of a single breaking section share
# the same packet: even the largest throw is well inside its half-period.
func _profile(x:float,z:float,t:float,geo:Vector2,ca:Vector3,xbank:float,height_only:=false) -> Vector4:
	var d := z-ca.x
	# A broad windward swell bends into a compact, scooped lee face. The
	# rational crest has rounded shoulders and a long foot, rather than a
	# Gaussian mound. Individual packets have different steepness/periods.
	var width := (.81+.19*ca.y)*(1.+.13*sin(21.*ca.y))
	var w := (.024 if d>=0. else .0045)/width
	var inv := 1./(1.+d*d*w)
	var f := inv*inv
	var trough := d-10.5
	var e := 1./(1.+.036*trough*trough)
	var l := clampf((absf(d)-16.0)/5.5,0.0,1.0)
	var env := 1.0-l*l*(3.0-2.0*l)
	var s := clampf((z+4.0)/22.0,0.0,1.0)
	var shoal := 1.0-s*s*(3.0-2.0*s)
	var offshore:=_ramp(-124.,-65.,z)
	var inside:=_ramp(-20.,-.5,z)
	var bank:=(.16+.84*offshore.x)*(1.-.94*inside.x)
	var outer:=_ramp(34.,90.,absf(xbank))
	var side:=1.-.46*outer.x
	# Successive sections unload at different rates as the peak runs along the bank.
	var phase := .117*xbank + .082*ca.x
	var gain := 1. + .085*cos(phase)
	var gain_rate := -.085*sin(phase)
	var v := (10.80*f-1.90*e*e)*ca.y
	var p := 0.075*x-0.11*z+t*0.68
	# A second swell crosses the main train in open water. Fade it over the
	# reef so it cannot make the wash on the sand or the paddle entry jump.
	var cross_gain:=_ramp(14.,58.,-z)
	var q:=.18*x+.21*z-1.42*t
	var cross_h:=.28*sin(q)
	var raw:=v*env*bank*side*gain+.12*sin(p)+cross_gain.x*cross_h
	var h:=shoal*raw
	var low:=-INF
	var mix_water:=1.
	if h<.15 and z<2. and z> -65.:
		low=_floor_height(x,z)
		if h<low+.14:
			mix_water=clampf(.5+.5*(h-low)/.14,0.,1.)
			h=lerpf(low,h,mix_water)+.14*mix_water*(1.-mix_water)
	if height_only: return Vector4(h,0.,0.,0.)

	var env_d := -6.0*l*(1.0-l)*signf(d)/5.5
	var sz := -6.0*s*(1.0-s)/22.0
	var bz:=.84*offshore.y*(1.-.94*inside.x)-(.16+.84*offshore.x)*.94*inside.y
	var sx:=-.46*outer.y*signf(xbank)*geo.y
	var dv := (-43.2*w*d*f*inv+.2736*trough*e*e*e)*ca.y
	var slope := (dv*env+v*env_d)*bank*side
	var swell := v*env*bank*side*gain_rate
	slope *= gain
	var rc:=.12*cos(p)
	var qc:=.28*cross_gain.x*cos(q)
	var gx:=shoal*(-slope*ca.z+v*env*bank*sx*gain+swell*(.117*geo.y+.082*ca.z)+rc*.075+qc*.18)
	var gz:=shoal*(slope+v*env*bz*side*gain-rc*.11+qc*.21-cross_gain.y*cross_h)+raw*sz
	# Only the moving parts contribute to dh/dt. The gradient of this smooth
	# maximum with the *fixed* reef weights the water derivative by mix_water.
	var ht:=shoal*(SPEED*(.082*swell-slope)+rc*.68-qc*1.42)*mix_water
	if mix_water<1.:
		var bgrad:=Vector2(_floor_height(x+.06,z)-_floor_height(x-.06,z),_floor_height(x,z+.06)-_floor_height(x,z-.06))/.12
		gx=lerpf(bgrad.x,gx,mix_water)
		gz=lerpf(bgrad.y,gz,mix_water)
	return Vector4(h,gx,gz,ht)

func _ocean(x:float,z:float,t:float,height_only:=false) -> Vector4:
	if z>=18.: return Vector4.ZERO
	var geo:=_reef(x)
	var id:=_packet_id(geo.x,z,t)
	return _profile(x,z,t,geo,_crest_at(geo,t,id),_bank_offset(geo.x,id),height_only)

func sample_height(x: float,z: float,t: float) -> float:
	return _ocean(x,z,t,true).x

func sample_normal(x: float,z: float,t: float) -> Vector3:
	var a := _ocean(x,z,t)
	return Vector3(-a.y,1.0,-a.z).normalized()

func _velocity(x:float,a:Vector4) -> Vector3:
	# D(h)/Dt = dh/dt + velocity.x*dh/dx + velocity.z*dh/dz.
	var vz:=clampf(a.x*.32,-1.3,4.)
	var vx:=.45*tanh(x/18.)*absf(vz)
	return Vector3(vx,a.w+vx*a.y+vz*a.z,vz)

func sample_velocity(x: float,z: float,t: float) -> Vector3:
	return _velocity(x,_ocean(x,z,t))

func sample_surface(x: float,z: float,t: float) -> Dictionary:
	var geo:=_reef(x)
	var id:=_packet_id(geo.x,z,t)
	var ca:=_crest_at(geo,t,id)
	var xb:=_bank_offset(geo.x,id)
	var a:=_profile(x,z,t,geo,ca,xb)
	var breaking:=_section_life(xb,ca.x)*exp(-.075*(z-ca.x)*(z-ca.x))
	return {"h":a.x,"n":Vector3(-a.y,1.0,-a.z).normalized(),"v":_velocity(x,a),"steepness":Vector2(a.y,a.z).length(),"breaking":breaking}

func _lip_life(x:float,id:int,c:float) -> float:
	return _section_life(_bank_offset(_reef(x).x,id),c)

func _section_life(xb:float,c:float) -> float:
	# The reef pitches first at the peak and progressively down each shoulder.
	# The cavity stays full while the jet falls; only after impact does the
	# aerated roller subside. It must exhaust itself before the swash.
	var age:=c-.16*(sqrt(xb*xb+16.)-4.)
	return smoothstep(-108.,-82.,age)*(1.-smoothstep(-35.,-17.,c))*(1.-.46*smoothstep(34.,90.,absf(xb)))

func _throw(x:float,id:int,scale:float,life:float) -> float:
	return sqrt(scale)*life*(10.65+.95*sin(.055*x+1.73*id)+.45*cos(.139*x-1.10*id))

func _pitch(x:float,id:int,c:float)->float:
	var bx:=_bank_offset(_reef(x).x,id)
	var age:=c-.30*(sqrt(bx*bx+9.)-3.)+3.8*tanh(.09*bx)*cos(2.4*id)+1.4*sin(.105*x+id)
	return smoothstep(-110.,-66.,age)

func _lip_vertex(x: float,u: float,ca: Vector3,life: float,h: float,endp: Vector4,toe: float) -> Vector3:
	# Thin plunging jet (cubic control polygon): leave the crown roughly
	# horizontally, overshoot the toe, then plunge back into the moving face.
	var dz:=toe*(u*(2.49+u*(-.09-1.40*u))-1.)
	var blend:=u*u*(1.60-.60*u)
	var lift:=ca.y*life*(1.65+.70*life)
	var y:=lerpf(h,endp.x,blend)+lift*u*(1.-u)*(1.-u)
	var join:=smoothstep(.88,1.,u)
	y=lerpf(y,endp.x+endp.z*dz-.12*life,join)
	return Vector3(x,y,ca.x+toe+dz)

func lip_at(x: float,u: float,t: float,offset: int=0) -> Vector3:
	# Three consecutive strips cover all nondegenerate jets, including
	# the outer break. Refraction shifts a packet's local crest by along
	# the headland; the bounded active band still fits three packet periods.
	var id:=ceili((-113.-FIRST-SPEED*t)/PERIOD)+1+offset
	var geo:=_reef(x)
	var ca:=_crest_at(geo,t,id)
	var xb:=_bank_offset(geo.x,id)
	var life:=_section_life(xb,ca.x)
	if life<=.001: return Vector3(x,0.,ca.x)
	var toe:=_throw(x,id,ca.y,life)
	var h:=_profile(x,ca.x,t,geo,ca,xb,true).x
	var endp:=_profile(x,ca.x+toe,t,geo,ca,xb)
	return _lip_vertex(x,u*_pitch(x,id,ca.x),ca,life,h,endp,toe)

func shell_contact(point: Vector3,t: float,radius: float) -> bool:
	var geo:=_reef(point.x)
	var id:=_packet_id(geo.x,point.z,t)
	var ca:=_crest_at(geo,t,id)
	return _shell(point,radius,t,geo,id,ca)

# Camera visibility needs both the bulk height and the lip at every sample.
# Classify them together to project the point onto the same packet only once.
func camera_solid(point:Vector3,t:float,radius:float)->bool:
	var geo:=_reef(point.x)
	var id:=_packet_id(geo.x,point.z,t)
	var ca:=_crest_at(geo,t,id)
	if point.y<_profile(point.x,point.z,t,geo,ca,_bank_offset(geo.x,id),true).x+.045: return true
	return _shell(point,radius,t,geo,id,ca)

func _shell(point:Vector3,radius:float,t:float,geo:Vector2,id:int,ca:Vector3)->bool:
	if ca.x<=-108. or ca.x>=-17.: return false
	var xb:=_bank_offset(geo.x,id)
	var life:=_section_life(xb,ca.x)
	if life<0.01: return false
	var toe:=_throw(point.x,id,ca.y,life)
	var r:=maxf(radius,0.0)+0.18*life
	if point.z<ca.x-r or point.z>ca.x+toe*1.55+r:
		return false
	var h:=_profile(point.x,ca.x,t,geo,ca,xb,true).x
	if point.y>h+ca.y*1.35*life+r: return false
	var endp:=_profile(point.x,ca.x+toe,t,geo,ca,xb)
	var last:=Vector3(point.x,h,ca.x)
	var reach:=_pitch(point.x,id,ca.x)
	for i in range(1,LIP_SPANS+1):
		var next:=_lip_vertex(point.x,reach*i/LIP_SPANS,ca,life,h,endp,toe)
		var diff:=next-last
		var along:=clampf((point-last).dot(diff)/maxf(diff.length_squared(),0.000001),0.,1.)
		if point.distance_squared_to(last+along*diff)<=r*r:
			return true
		last=next
	return false

# First overhead intersection, on the very same spans used for collision.
# The falling part beyond the toe is spray, not a second playable pocket.
func _roof(x:float,z:float,t:float) -> Vector2:
	var geo:=_reef(x)
	var id:=_packet_id(geo.x,z,t)
	var ca:=_crest_at(geo,t,id)
	if ca.x<=-108. or ca.x>=-17. or z<=ca.x: return Vector2(INF,0.)
	var xb:=_bank_offset(geo.x,id)
	var life:=_section_life(xb,ca.x)
	var toe:=_throw(x,id,ca.y,life)
	if life<.1 or z>=ca.x+toe: return Vector2(INF,0.)
	var h:=_profile(x,ca.x,t,geo,ca,xb,true).x
	var endp:=_profile(x,ca.x+toe,t,geo,ca,xb)
	var last:=Vector3(x,h,ca.x)
	var reach:=_pitch(x,id,ca.x)
	for i in range(1,LIP_SPANS+1):
		var next:=_lip_vertex(x,reach*i/LIP_SPANS,ca,life,h,endp,toe)
		if next.z>=z:
			var roof:=lerpf(last.y,next.y,(z-last.z)/maxf(.00001,next.z-last.z))-.18*life
			return Vector2(roof,life)
		last=next
	return Vector2(INF,0.)

## Underside of the overhead sheet, in world metres. INF means open sky.
func tube_roof(x:float,z:float,t:float) -> float:
	return _roof(x,z,t).x

func tube_amount(point:Vector3,t:float) -> float:
	var section:=_roof(point.x,point.z,t)
	if section.y<=0. or point.y>=section.x: return 0.
	var floor_y:=sample_height(point.x,point.z,t)
	return section.y*smoothstep(.03,.85,section.x-point.y)*smoothstep(.2,1.3,point.y-floor_y)

# Track one physical cross-section of the moving swell. A trailing eye at
# another alongshore position retains the rider's distance from the local lip,
# instead of orbiting through the wave or switching to the opposite shoulder.
func chase_eye(p:Vector3,dx:float,dz:float,clearance:float,t:float)->Vector3:
	var geo:=_reef(p.x)
	var id:=_packet_id(geo.x,p.z,t)
	var crest:=_crest_at(geo,t,id)
	var x:=p.x+dx
	var z:=p.z+_crest(x,t,id).x-crest.x+dz
	var h:=sample_height(x,z,t)
	var v:=p.y-sample_height(p.x,p.z,t)+clearance
	var y:=h+maxf(.72,v)
	var roof:=tube_roof(x,z,t)
	if is_finite(roof) and p.y<tube_roof(p.x,p.z,t):
		y=minf(y,maxf(h+.50,roof-.56))
	return Vector3(x,y,z)

func _ride_z(x:float,t:float,id:int) -> float:
	var ca:=_crest(x,t,id)
	return ca.x+.52*_throw(x,id,ca.y,_lip_life(x,id,ca.x))

## Centre of open water beneath the rolling lip, and its moving tangent.
## The lateral capture band is for aiming only: physical cover is _roof.
func ride_line(x:float,z:float,t:float) -> Vector3:
	var geo:=_reef(x)
	var id:=_packet_id(geo.x,z,t)
	var ca:=_crest_at(geo,t,id)
	if ca.x <= -108. or ca.x >= -17.: return Vector3(INF,0.,0.)
	var xb:=_bank_offset(geo.x,id)
	var spread:=sqrt(xb*xb+16.)
	var age:=ca.x-.16*(spread-4.)
	var rise:=_ramp(-108.,-82.,age)
	var shore:=_ramp(-35.,-17.,ca.x)
	var outer:=_ramp(34.,90.,absf(xb))
	var side:=1.-.46*outer.x
	var life:=rise.x*(1.-shore.x)*side
	var width:=.52*_throw(x,id,ca.y,1.)
	var line:=ca.x+width*life
	if life<.20 or absf(z-line)>14.: return Vector3(INF,0.,0.)
	var d_age:=rise.y*(1.-shore.x)*side
	var dc:=d_age-rise.x*shore.y*side
	var db:=-.16*xb/spread*d_age-.46*rise.x*(1.-shore.x)*outer.y*signf(xb)
	var width_x:=.52*sqrt(ca.y)*(.05225*cos(.055*x+1.73*id)-.06255*sin(.139*x-1.10*id))
	return Vector3(line,ca.z*(1.+width*dc)+width*db*geo.y+width_x*life,SPEED*(1.+width*dc))
