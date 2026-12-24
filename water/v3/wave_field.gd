extends RefCounted
## Analytic A-frame swell in world metres. Public surface samples never return the tube roof.
## Geometry is mirrored in wave_math.gdshaderinc; no grid, texture upload or per-cell solver.
const PERIOD := 54.0
const SPEED := 5.1
const REEF := -22.0
const FIRST := -51.0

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
	x=_reef(x).x
	return floori((z-FIRST-SPEED*t+0.52*(sqrt(x*x+49.0)-7.0)-.26*x+_refract(x))/PERIOD+0.5)

func _crest(x: float,t: float,id: int) -> Vector3:
	var geo:=_reef(x)
	x=geo.x
	var bx := x-6.0*sin(2.15*id)
	var ax := sqrt(bx*bx+36.0)
	var ph := .047*x+1.6*id
	var c := FIRST+SPEED*t+id*PERIOD-.52*(ax-6.0)+.26*x+1.35*sin(ph)-_refract(x)
	var a := (2.25 if posmod(id+3,7)==0 else 1.0)*(0.97+0.05*cos(id*2.4))
	return Vector3(c,a,geo.y*(-.52*bx/ax+.26+.06345*cos(ph)-.42*(1.-exp(-maxf(x,0.)/5.))))

func _life(c: float) -> float:
	return smoothstep(-48.0,-29.0,c)*(1.0-smoothstep(-12.0,6.0,c))

const Bed = preload("res://water/v2/coast_bed.gd")

func _ramp(lo:float,hi:float,v:float) -> Vector2:
	var s:=clampf((v-lo)/(hi-lo),0.,1.)
	return Vector2(s*s*(3.-2.*s),6.*s*(1.-s)/(hi-lo))

func _floor_height(x:float,z:float) -> float:
	var bed:float=Bed.height(x,z)
	var layer:=maxf(0.,-bed)*.68
	var k:=maxf(0.,1.-absf(layer-1.05)/.18)
	return bed+minf(layer,1.05)-.045*k*k

func _ocean(x: float,z: float,t: float) -> Vector4:
	var id:=_id(x,z,t)
	var ca := _crest(x,t,id)
	var d := z-ca.x
	var w := 0.034 if d>=0.0 else 0.012
	var f := exp(-d*d*w)
	var e := exp(-0.024*(d-10.0)*(d-10.0))
	var l := clampf((absf(d)-16.0)/5.5,0.0,1.0)
	var env := 1.0-l*l*(3.0-2.0*l)
	var env_d := -6.0*l*(1.0-l)*signf(d)/5.5
	var s := clampf((z+4.0)/22.0,0.0,1.0)
	var shoal := 1.0-s*s*(3.0-2.0*s)
	var sz := -6.0*s*(1.0-s)/22.0
	var offshore:=_ramp(-98.,-43.,z)
	var inside:=_ramp(-23.,-.5,z)
	var bank:=(.16+.84*offshore.x)*(1.-.94*inside.x)
	var bz:=.84*offshore.y*(1.-.94*inside.x)-(.16+.84*offshore.x)*.94*inside.y
	var geo:=_reef(x)
	var xbank:=geo.x-(6.*sin(2.15*id)+7.*sin(1.7*id+.71))
	var outer:=_ramp(24.0,85.,absf(xbank))
	var side:=1.-.85*outer.x
	var sx:=-.85*outer.y*signf(xbank)*geo.y
	var v := (10.45*f-1.65*e)*ca.y
	var dv := (-20.9*w*d*f+0.0792*(d-10.0)*e)*ca.y
	var p := 0.075*x-0.11*z+t*0.68
	var rc := 0.12*cos(p)
	var raw := v*env*bank*side+0.12*sin(p)
	var slope := dv*env+v*env_d
	var h:=shoal*raw
	var gx:=shoal*(-slope*ca.z*bank*side+v*env*bank*sx+rc*.075)
	var gz:=shoal*(slope*bank*side+v*env*bz*side-rc*.11)+raw*sz
	if h < 0.0 and z < 0.0 and z > -65.0:
		var low:=_floor_height(x,z)
		if h < low+.14:
			var bgrad:=Vector2(_floor_height(x+.06,z)-_floor_height(x-.06,z),_floor_height(x,z+.06)-_floor_height(x,z-.06))/.12
			var a:=clampf(.5+.5*(h-low)/.14,0.,1.)
			h=lerpf(low,h,a)+.14*a*(1.-a)
			gx=lerpf(bgrad.x,gx,a)
			gz=lerpf(bgrad.y,gz,a)
	return Vector4(h,gx,gz,_lip_life(x,id,ca.x)*exp(-0.075*d*d))

func sample_height(x: float,z: float,t: float) -> float:
	return _ocean(x,z,t).x

func sample_normal(x: float,z: float,t: float) -> Vector3:
	var a := _ocean(x,z,t)
	return Vector3(-a.y,1.0,-a.z).normalized()

func _velocity(x: float,z: float,t: float,a: Vector4) -> Vector3:
	# The fluid follows the moving face but not the speed of the wave crest.
	# D(h)/Dt = dh/dt + velocity.x*dh/dx + velocity.z*dh/dz. The fixed
	# reef/shore gradients do not travel at packet speed (especially at low tide).
	var vz:=clampf(a.x*.32,-1.3,4.)
	var vx:=.45*tanh(x/18.)*absf(vz)
	var ht:=(sample_height(x,z,t+.01)-sample_height(x,z,t-.01))/.02
	return Vector3(vx,ht+vx*a.y+vz*a.z,vz)

func sample_velocity(x: float,z: float,t: float) -> Vector3:
	return _velocity(x,z,t,_ocean(x,z,t))

func sample_surface(x: float,z: float,t: float) -> Dictionary:
	var a := _ocean(x,z,t)
	return {"h":a.x,"n":Vector3(-a.y,1.0,-a.z).normalized(),"v":_velocity(x,z,t,a),"steepness":Vector2(a.y,a.z).length(),"breaking":a.w}

func _lip_life(x:float,id:int,c:float) -> float:
	x=_reef(x).x
	var peak:=6.*sin(2.15*id)+7.*sin(1.7*id+.71)
	var age:=c-.22*(sqrt((x-peak)*(x-peak)+9.)-3.)
	# A late-peeling shoulder still runs out of water at the inside bank.
	# Spend the overturning sheet here; the bulk below it continues as swash.
	return _life(age)*(1.-smoothstep(-26.,-8.,c))*(1.-.85*smoothstep(24.0,85.,absf(x-peak)))

# Reef sections pitch by different amounts. The toe is a travelling curve, not
# a uniform line painted parallel to the crest. Giants throw a wider lip.
func _throw(x:float,id:int,scale:float,life:float) -> float:
	return sqrt(scale)*life*(7.15+.45*sin(.067*x+1.73*id))

# A breaking point advances outwards from the peak. The tongue has a free
# airborne end until its local drop has actually reached the trough.
func _pitch(x:float,id:int,c:float)->float:
	var bx:=_reef(x).x-6.*sin(2.15*id)-7.*sin(1.7*id+.71)
	var age:=c-.31*(sqrt(bx*bx+9.)-3.)+.55*sin(.065*x+id)
	return smoothstep(-48.,-29.,age)

func _lip_vertex(x: float,u: float,ca: Vector3,life: float,h: float,endp: Vector4,toe: float) -> Vector3:
	var arc:=sin(PI*u)
	var dz:=toe*(u+.95*arc*(0.6+(1.-0.6)*sin(.5*PI*u))-1.)
	var y:=lerpf(h,endp.x,u*u*(2.-u))+ca.y*3.6*u*(1.-u)*(1.-u)*life
	# Match displaced face *and* gradient; the last centimetres plunge below
	# the surface, so there is no coincident geometry or visible hard rim.
	var join:=smoothstep(.76,1.,u)
	y=lerpf(y,endp.x+endp.z*dz-.12*life,join)
	return Vector3(x,y,ca.x+toe+dz)

func lip_at(x: float,u: float,t: float,offset: int=0) -> Vector3:
	var id:=_id(0.0,REEF,t)+offset
	var ca:=_crest(x,t,id)
	var life:=_lip_life(x,id,ca.x)
	if life<=.001: return Vector3(x,0.,ca.x)
	var toe := _throw(x,id,ca.y,life)
	return _lip_vertex(x,u*_pitch(x,id,ca.x),ca,life,sample_height(x,ca.x,t),_ocean(x,ca.x+toe,t),toe)

func shell_contact(point: Vector3,t: float,radius: float) -> bool:
	var id:=_id(point.x,point.z,t)
	var ca:=_crest(point.x,t,id)
	var life:=_lip_life(point.x,id,ca.x)
	if life<0.01:
		return false
	var toe := _throw(point.x,id,ca.y,life)
	var r := maxf(radius,0.0)+0.18*life
	if point.z<ca.x-r or point.z>ca.x+toe*1.55+r:
		return false
	var h := sample_height(point.x,ca.x,t)
	var endp:=_ocean(point.x,ca.x+toe,t)
	if point.y<endp.x-r-.15*life or point.y>h+ca.y*1.35*life+r:
		return false
	var last := Vector3(point.x,h,ca.x)
	var reach:=_pitch(point.x,id,ca.x)
	for i in range(1,13):
		var next := _lip_vertex(point.x,reach*i/12.0,ca,life,h,endp,toe)
		var diff := next-last
		var along := clampf((point-last).dot(diff)/maxf(diff.length_squared(),0.000001),0.0,1.0)
		if point.distance_squared_to(last+along*diff)<=r*r:
			return true
		last=next
	return false

func tube_amount(point:Vector3,t:float) -> float:
	var id:=_id(point.x,point.z,t)
	var ca:=_crest(point.x,t,id)
	var life:=_lip_life(point.x,id,ca.x)
	var toe:=_throw(point.x,id,ca.y,life)
	var from_root:=point.z-ca.x
	if life<.1 or from_root<=0. or from_root>=toe:
		return 0.
	var floor_y:=sample_height(point.x,point.z,t)
	if point.y<=floor_y: return 0.
	var h:=sample_height(point.x,ca.x,t)
	var endp:=_ocean(point.x,ca.x+toe,t)
	var last:=Vector3(point.x,h,ca.x)
	# Intersect the actual parametric sheet above the head, not wave energy.
	var reach:=_pitch(point.x,id,ca.x)
	for i in range(1,13):
		var next:=_lip_vertex(point.x,reach*i/12.,ca,life,h,endp,toe)
		if last.z<=point.z and next.z>=point.z:
			var roof:=lerpf(last.y,next.y,(point.z-last.z)/maxf(.00001,next.z-last.z))-.18*life
			if point.y>=roof: return 0.
			return life*smoothstep(.03,.85,roof-point.y)*smoothstep(.2,1.3,point.y-floor_y)
		last=next
	return 0.

func _ride_z(x:float,t:float,id:int) -> float:
	var ca:=_crest(x,t,id)
	return ca.x+3.36*sqrt(ca.y)*_lip_life(x,id,ca.x)

## Navigable pocket centre, local dy/dx in XZ and shoreward phase speed.
## Infinity means there is no breaking shoulder close enough to aim for.
func ride_line(x:float,z:float,t:float) -> Vector3:
	var id:=_id(x,z,t)
	var ca:=_crest(x,t,id)
	if _lip_life(x,id,ca.x)<.28:
		return Vector3(INF,0.,0.)
	var line:=_ride_z(x,t,id)
	if absf(z-line)>9.0:
		return Vector3(INF,0.,0.)
	return Vector3(line,(_ride_z(x+.08,t,id)-_ride_z(x-.08,t,id))/.16,(_ride_z(x,t+.02,id)-_ride_z(x,t-.02,id))/.04)
