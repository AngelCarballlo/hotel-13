extends RefCounted
## Water's only clock is the fixed simulation time passed by the caller.
## The bed and the re-entrant shell are separate: do not use max(roof, bed) for buoyancy.

const REEF_Z := -32.0
const WAVELENGTH := 48.0
const PHASE_SPEED := 2.34
const CREST_SKEW := 0.36
const PEEL_SPEED := PHASE_SPEED / CREST_SKEW
const POCKET_SPACING := WAVELENGTH / CREST_SKEW
const SPENT_START_X := -26.4
const START_ANGLE := -0.54
const START_SIN := -0.51413599
const START_COS := 0.85770868
const EPS := 0.035

static var severity: float = 0.55
static var session_phase: float = 0.0
static var _phase_speed: float = PHASE_SPEED
static var _set_wander: float = 0.0

## Severity 0 = relaxed groundswell; 1 = deeper troughs, heavier roof, faster orbital flow.
static func configure(value: float = 0.55, seed_value: int = 0) -> void:
	severity = clampf(value, 0.0, 1.0)
	session_phase = TAU * fposmod(float(seed_value % 8191) * 0.61803398875, 1.0)
	_phase_speed = PHASE_SPEED*(1.0+0.29*(severity-0.55)+0.067*sin(session_phase))
	_set_wander = (severity-0.55)*0.84+0.37*sin(session_phase)

static func _travel(t: float) -> float:
	if _set_wander==0.0:
		return _phase_speed*t
	return _phase_speed*t+_set_wander*(sin(0.13*t+session_phase)-sin(session_phase))

static func _warp(x: float, t: float) -> float:
	return 0.75 * sin(0.044*x+0.11*t+session_phase) + 0.27*sin(0.092*x-0.14*t+session_phase*1.7)

static func _signed_phase(x: float, z: float, t: float) -> float:
	return fposmod(z-REEF_Z-_travel(t)+CREST_SKEW*x-_warp(x,t)+0.5*WAVELENGTH,WAVELENGTH)-0.5*WAVELENGTH

## Nearest crest of the incident train to the offshore reef. Only used continuously inside each break.
static func crest_z(x: float, t: float) -> float:
	return REEF_Z + fposmod(_travel(t)-CREST_SKEW*x+_warp(x,t)+0.5*WAVELENGTH,WAVELENGTH)-0.5*WAVELENGTH

static func pocket_x_near(x: float,t: float) -> float:
	var moving := _travel(t)/CREST_SKEW
	return moving + roundf((x-moving)/POCKET_SPACING)*POCKET_SPACING

static func _reef(z: float) -> float:
	return smoothstep(-66.0,-36.0,z) * (1.0-smoothstep(-24.0,-13.0,z))

static func _pulse(d: float, width: float) -> float:
	var r := d/width
	var p := maxf(0.0,1.0-r*r)
	return p*p*p

static func _set_at(x: float,t: float) -> float:
	return 0.91+0.09*cos(x*0.052-0.19*t+session_phase)+0.055*sin(x*0.121+0.165*t+session_phase*0.7)

## Precompute alongshore coefficients once per X for a whole Z strip. Pure value, no cache or shared thread state.
static func prepare_column(x: float,t: float) -> Vector4:
	return Vector4(fposmod(-REEF_Z-_travel(t)+CREST_SKEW*x-_warp(x,t),WAVELENGTH),_set_at(x,t),fposmod(x*0.059-t*0.55+session_phase*1.3,TAU), fposmod(x*0.137-t*0.61+session_phase*0.3,TAU))

static func height_in_column(column: Vector4,z: float) -> float:
	var wet := 1.0-smoothstep(-7.0,2.0,z)
	if wet <= 0.0:
		return 0.0
	var bank := _reef(z)
	var d := fposmod(z+column.x+0.5*WAVELENGTH,WAVELENGTH)-0.5*WAVELENGTH
	var front := 13.9-8.25*bank
	var back := 18.9-5.45*bank
	var a := (0.55+severity+(1.48+3.62*severity)*bank)*column.y
	# Compact C² pulse, asymmetric after shoaling. Remove DC so mean water is sea level.
	var primary := a*(_pulse(d,back if d<0.0 else front) - (front+back)*0.457142857/WAVELENGTH)
	var hollow := (0.33+0.60*severity)*bank*(_pulse(d-6.0,6.6)-0.125714286)
	var cross_swell := (0.14+severity*0.12)*sin(z*0.127+column.z)+0.075*sin(column.w-z*0.092)
	return wet*(primary-hollow+cross_swell)

static func sample_height(x: float,z: float,t: float) -> float:
	return height_in_column(prepare_column(x,t),z)

static func sample_normal(x: float, z: float, t: float) -> Vector3:
	return Vector3(sample_height(x-EPS,z,t)-sample_height(x+EPS,z,t),2.0*EPS,sample_height(x,z-EPS,t)-sample_height(x,z+EPS,t)).normalized()

static func wave_energy(x: float, z: float, t: float) -> float:
	var d := _signed_phase(x,z,t)
	var face := smoothstep(-11.0,-1.0,d) * (1.0-smoothstep(3.2,12.0,d))
	return clampf((0.08+face*(0.68+0.37*severity)*_reef(z))*(1.0-smoothstep(-5.0,1.0,z)),0.0,1.0)

static func sample_velocity(x: float,z: float,t: float) -> Vector3:
	var e := wave_energy(x,z,t)
	var wet := 1.0-smoothstep(-7.0,2.0,z)
	var orbital := cos(TAU*_signed_phase(x,z,t)/WAVELENGTH)
	var vx := wet*(0.14+0.26*orbital+e*(0.45+severity*0.47))
	var vz := wet*(0.19+(0.50+severity*0.3)*orbital + e*(0.58+severity*0.71))
	# Material surface condition: v.y = h_t + v.x*h_x + v.z*h_z.
	var n := sample_normal(x,z,t)
	var ht := (sample_height(x,z,t+EPS)-sample_height(x,z,t-EPS))/(2.0*EPS)
	return Vector3(vx,ht-(n.x*vx+n.z*vz)/maxf(0.01,n.y),vz)

static func breaker_strength(x: float,t: float) -> float:
	var age := x-pocket_x_near(x,t)
	return smoothstep(-39.0,-25.5,age)*(1.0-smoothstep(10.0,31.0,age))

class BreakSection:
	var x: float
	var t: float
	var crest: float
	var h: float
	var power: float
	var age: float
	var collapse: float
	var rx: float
	var ry: float
	var end_angle: float
	var column: Vector4

## One immutable cross section, reused by the renderer instead of re-evaluating per vertex.
static func break_section(x: float,t: float) -> BreakSection:
	var s := BreakSection.new()
	s.x=x
	s.t=t
	s.crest=crest_z(x,t)
	s.column=prepare_column(x,t)
	s.h=height_in_column(s.column,s.crest)
	var age := x-pocket_x_near(x,t)
	s.age=age
	s.power=breaker_strength(x,t)
	s.collapse=1.0-smoothstep(-26.5,-8.0,age)
	var size := 0.68+severity*0.58
	s.rx=s.power*size*(3.28+0.23*sin(x*0.133+0.17*t+session_phase)+0.10*sin(x*0.31-t*0.3))
	s.ry=s.power*(0.53+0.81*severity)*(2.12+0.27*sin(x*0.146+0.21*t+session_phase)+0.13*sin(x*0.319-0.18*t))
	var hook := maxf(1.96,2.19+0.18*sin(x*0.163-0.12*t)+0.11*sin(x*0.382+0.28*t+session_phase)+0.15*s.collapse)
	# Ahead of the barrel the lip unrolls upward before narrowing; it does not cap the tunnel like a pipe.
	s.end_angle=lerpf(hook,-0.10,smoothstep(7.5,23.5,age))
	return s

static func _profile_y(s: BreakSection, z: float, cs: float) -> float:
	var roof := s.h+s.ry*(cs-START_COS)
	# Real closeout: the overhead curtain physically falls onto the face behind the peeling pocket.
	if s.collapse>0.0:
		roof=lerpf(roof,height_in_column(s.column,z),s.collapse)
	return roof

## angle in [0, PI] from crest weld to free lip; its last quarter doubles back towards the face.
static func section_point(s: BreakSection, angle: float) -> Vector3:
	var theta := lerpf(START_ANGLE,s.end_angle,clampf(angle/PI,0.0,1.0))
	var z := s.crest+s.rx*(sin(theta)-START_SIN)
	return Vector3(s.x,_profile_y(s,z,cos(theta)),z)

static func breaker_point(u: float, angle: float,t: float) -> Vector3:
	return section_point(break_section(u,t),angle)

static func tube_lane(x: float,t: float) -> Vector3:
	var s := break_section(x,t)
	var z := s.crest + maxf(2.4,s.rx)*1.01
	return Vector3(x,height_in_column(s.column,z),z)

## Return lowest sheet height at this Z, not necessarily the upper arc. Infinite if no roof exists.
static func _roof(s: BreakSection,z: float) -> float:
	if s.rx<=0.015:
		return INF
	var sn := (z-s.crest)/s.rx+START_SIN
	var limit:=1.0 if s.end_angle>=PI*.5 else sin(s.end_angle)
	if sn<START_SIN or sn>limit:
		return INF
	var cs := sqrt(maxf(0.0,1.0-sn*sn))
	if s.end_angle>PI*.5 and sn>=sin(s.end_angle):
		cs = -cs
	return _profile_y(s,z,cs)

static func tube_clearance(x: float,z: float,t: float) -> float:
	var roof := _roof(break_section(x,t),z)
	return 0.0 if roof==INF else maxf(0.0,roof-sample_height(x,z,t))

static func tube_amount(pos: Vector3,t: float) -> float:
	var s := break_section(pos.x,t)
	var roof := _roof(s,pos.z)
	if roof==INF or pos.y>roof+0.12:
		return 0.0
	var floor_y := sample_height(pos.x,pos.z,t)
	if pos.y<floor_y-0.45:
		return 0.0
	var breadth := (pos.z-s.crest)/(s.rx*(1.0-START_SIN))
	return s.power*smoothstep(0.18,0.51,breadth)*(1.0-smoothstep(0.88,1.02,breadth))*smoothstep(0.75,2.0,roof-floor_y)

static func seam_mix(age: float,q: float) -> float:
	var onset:=SPENT_START_X+.72*sin(PI*q)+.94*q
	return smoothstep(onset,onset+5.25,age)

## Outward thickness of the solid crown. Never inflate the free space on the cavity side.
static func sheet_thickness(age: float,q: float) -> float:
	var power:=smoothstep(-39,-25.5,age)*(1.0-smoothstep(10,31,age))
	var scallop:=.5+.5*sin(age*.86+1.9*q+.66*sin(age*.31))
	return seam_mix(age,q)*smoothstep(0.0,.22,q)*power*smoothstep(-26.5,-8.0,age)*(.12+.18*sin(PI*q*.77))*(.91+.09*scallop)*lerpf(1.0,0.07,smoothstep(.61,.96,q))

## Sphere against the actual roll, including near-vertical rim and the returning lower branch.
## Longitudinal slope is shallow; enlarge slightly for the YZ slice projection.
static func shell_contact(pos: Vector3,t: float,radius: float=0.16) -> bool:
	var s := break_section(pos.x,t)
	var r := maxf(0.005,radius)*1.08+0.008
	if s.power<0.05 or pos.z<s.crest-r or pos.z>s.crest+s.rx*(1.0-START_SIN)+r+.32:
		return false
	var p := Vector2(pos.z,pos.y)
	var a := Vector2(s.crest,s.h)
	for i in range(1,19):
		var next := section_point(s,PI*float(i)/18.0)
		var b := Vector2(next.z,next.y)
		var ab:=b-a
		var u:=clampf((p-a).dot(ab)/maxf(0.000001,ab.length_squared()),0.0,1.0)
		var d:=p-(a+ab*u)
		if d.length_squared()<=r*r:
			return true
		if d.length_squared()<(r+.32)*(r+.32):
			var outside:=Vector2(-ab.y,ab.x).normalized()
			var shell:=sheet_thickness(s.age,(i-1.0+u)/18.0)
			if (d-outside*clampf(d.dot(outside),0.0,shell)).length_squared()<=r*r:
				return true
		a=b
	return false
