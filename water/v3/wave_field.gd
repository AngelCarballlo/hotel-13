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
	var q:=fposmod(x+64.,256.)-64.
	var deriv:=1.
	if q>64.:
		q=128.-q
		deriv=-1.
	var a:=absf(q)-52.
	if a<=0.: return Vector2(q,deriv)
	var phase:=a*(PI/24.)
	return Vector2(signf(q)*(52.+sin(phase)*(24./PI)),deriv*cos(phase))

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
	var c := FIRST+SPEED*t+id*PERIOD-.52*(ax-6.0)+.26*x+1.35*sin(ph)-_refract(x)
	var a := (2.25 if posmod(id+3,7)==0 else 1.0)*(0.97+0.05*cos(id*2.4))
	return Vector3(c,a,geo.y*(-.52*bx/ax+.26+.06345*cos(ph)-.42*(1.-exp(-maxf(x,0.)/5.))))

func _bank_offset(q:float,id:int) -> float:
	return q-6.*sin(2.15*id)-7.*sin(1.7*id+.71)

func _life(c: float) -> float:
	return smoothstep(-48.0,-29.0,c)*(1.0-smoothstep(-12.0,6.0,c))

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
	var w := 0.034 if d>=0.0 else 0.009
	var f := exp(-d*d*w)
	var e := exp(-0.024*(d-10.0)*(d-10.0))
	var l := clampf((absf(d)-16.0)/5.5,0.0,1.0)
	var env := 1.0-l*l*(3.0-2.0*l)
	var s := clampf((z+4.0)/22.0,0.0,1.0)
	var shoal := 1.0-s*s*(3.0-2.0*s)
	var offshore:=_ramp(-98.,-43.,z)
	var inside:=_ramp(-23.,-.5,z)
	var bank:=(.16+.84*offshore.x)*(1.-.94*inside.x)
	var outer:=_ramp(24.0,85.,absf(xbank))
	var side:=1.-.85*outer.x
	# Successive sections unload at different rates as the peak runs along the bank.
	var phase := .117*xbank + .082*ca.x
	var gain := 1. + .085*cos(phase)
	var gain_rate := -.085*sin(phase)
	var v := (10.45*f-1.65*e)*ca.y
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
	var sx:=-.85*outer.y*signf(xbank)*geo.y
	var dv := (-20.9*w*d*f+0.0792*(d-10.0)*e)*ca.y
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
	var age:=c-.22*(sqrt(xb*xb+9.)-3.)
	# A late-peeling shoulder still runs out of water at the inside bank.
	return _life(age)*(1.-smoothstep(-26.,-8.,c))*(1.-.85*smoothstep(24.,85.,absf(xb)))

# Reef sections pitch by different amounts. The toe is a travelling curve, not
# a uniform line painted parallel to the crest. Giants throw a wider lip.
func _throw(x:float,id:int,scale:float,life:float) -> float:
	return sqrt(scale)*life*(7.15+.62*sin(.067*x+1.73*id)+.23*cos(.155*x-1.10*id))

# A breaking point advances outwards from the peak. The tongue has a free
# airborne end until its local drop has actually reached the trough.
func _pitch(x:float,id:int,c:float)->float:
	var bx:=_bank_offset(_reef(x).x,id)
	var age:=c-.23*(sqrt(bx*bx+9.)-3.)+4.2*tanh(.09*bx)*cos(2.4*id)+1.2*sin(.19*x+id)+.44*sin(.57*x-.14*c)
	return smoothstep(-51.,-31.,age)

func _lip_vertex(x: float,u: float,ca: Vector3,life: float,h: float,endp: Vector4,toe: float) -> Vector3:
	var arc:=sin(PI*u)
	# A pitching lip first jets outward, then steepens. A fully developed
	# barrel has more headroom than a spilling shoulder at equal height.
	var curl:=.95+.04*life
	var lift:=ca.y*(3.6+1.6*life)*life
	var dz:=toe*(u+curl*arc*(.6+.4*sin(.5*PI*u))-1.)
	var y:=lerpf(h,endp.x,u*u*(2.-u))+lift*u*(1.-u)*(1.-u)
	# Match displaced face *and* gradient; the last centimetres plunge below
	# the surface, so there is no coincident geometry or visible hard rim.
	var join:=smoothstep(.76,1.,u)
	y=lerpf(y,endp.x+endp.z*dz-.12*life,join)
	return Vector3(x,y,ca.x+toe+dz)

func lip_at(x: float,u: float,t: float,offset: int=0) -> Vector3:
	var id:=_id(0.0,REEF,t)+offset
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
	if ca.x<=-48. or ca.x>=-8.: return false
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
	if ca.x<=-48. or ca.x>=-8. or z<=ca.x: return Vector2(INF,0.)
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

func _ride_z(x:float,t:float,id:int) -> float:
	var ca:=_crest(x,t,id)
	return ca.x+3.36*sqrt(ca.y)*_lip_life(x,id,ca.x)

## Navigable pocket centre, local dz/dx and shoreward phase speed.
## Infinity means there is no breaking shoulder close enough to aim for.
func ride_line(x:float,z:float,t:float) -> Vector3:
	var geo:=_reef(x)
	var id:=_packet_id(geo.x,z,t)
	var ca:=_crest_at(geo,t,id)
	if ca.x<=-48. or ca.x>=-8.: return Vector3(INF,0.,0.)
	var xb:=_bank_offset(geo.x,id)
	var spread:=sqrt(xb*xb+9.)
	var age:=ca.x-.22*(spread-3.)
	# Differentiate the two envelopes of _section_life and the fixed reef
	# in place. The camera and steering can share a single section query.
	var rise:=_ramp(-48.,-29.,age)
	var fall:=_ramp(-12.,6.,age)
	var shore:=_ramp(-26.,-8.,ca.x)
	var outer:=_ramp(24.,85.,absf(xb))
	var shape:=rise.x*(1.-fall.x)
	var side:=1.-.85*outer.x
	var life:=shape*(1.-shore.x)*side
	var width:=3.36*sqrt(ca.y)
	var line:=ca.x+width*life
	if life<.28 or absf(z-line)>9.: return Vector3(INF,0.,0.)
	var d_age:=(rise.y*(1.-fall.x)-rise.x*fall.y)*(1.-shore.x)*side
	var d_crest:=d_age-shape*shore.y*side
	var d_bank:=-.22*xb/spread*d_age-.85*shape*(1.-shore.x)*outer.y*signf(xb)
	var phase_gain:=1.+width*d_crest
	return Vector3(line,ca.z*phase_gain+width*d_bank*geo.y,SPEED*phase_gain)
