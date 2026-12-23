extends RefCounted
## A small bank of shallow-water transects, joined by interpolation alongshore.
## Offshore linear swell drives the boundary. Not a full 2D horizontal solver.

const Plunge := preload("res://water/v2/plunging_wave.gd")
var plunge: Plunge
const Hydro := preload("res://water/v2/hydro_core.gd")
const Bed := preload("res://water/v2/coast_bed.gd")
const Z0 := -68.0
const DZ := 0.5
const CELLS := 165
const X0 := -72.0
const DX := 9.0
var spacing := DX
const COUNT := 17
var strip_count := COUNT
const DT := 1.0 / 120.0
var step_seconds := DT
const PERIOD := 8.0
const HEIGHT := 3.1
const OBLIQUITY := 0.21
const TRANSITION := 14.0

const REENTRY_DENSITY := 1025.0
const MAX_REENTRIES := 64

class ReentryPulse:
	var x := 0.0
	var z := 0.0
	var radius := 0.0
	var jet_u := 0.0
	var down := 0.0
	var area := 0.0
	var duration := 0.0
	var age := 0.0

var reentry_mixing_m2_s := 0.65
var _reentries: Array[ReentryPulse] = []
var tick := 0
var _strips: Array[Hydro] = []
var _hints := PackedFloat64Array()
var _k := PackedFloat64Array()
var _u_scale := PackedFloat64Array()
var _render_heights := PackedFloat64Array()
var _render_xs := PackedFloat64Array()
var _render_strip := PackedInt32Array()
var _render_blend := PackedFloat64Array()
var _render_background := PackedFloat64Array()
var _render_weights := PackedFloat64Array()
var _render_edge_delta := PackedFloat64Array()


func reset(compact := false) -> bool:
	# Same cross-shore resolution and coast extent, fewer alongshore sections.
	strip_count = 7 if compact else COUNT
	spacing = DX * (COUNT-1) / (strip_count-1)
	step_seconds = 1.0/90.0 if compact else DT
	tick = 0
	_reentries.clear()
	_render_xs.clear()
	_strips.clear()
	_hints.resize(strip_count)
	_k.resize(strip_count)
	_u_scale.resize(strip_count)
	for i in strip_count:
		var x := X0 + spacing * i
		var hydro := Hydro.new()
		var profile := Bed.profile(x, Z0, DZ, CELLS)
		if not hydro.setup(profile,Z0,DZ,step_seconds):
			return false
		_strips.append(hydro)
		_hints[i] = hydro.breaker_z(PERIOD,HEIGHT)
		var c := Hydro.dispersive_speeds(PERIOD,-profile[0]).x
		_k[i] = TAU / (PERIOD*c)
		_u_scale[i] = c * cos(OBLIQUITY) / -profile[0]
	return true


# Start mobile sessions with the incoming set already at the reef.
func start_swell() -> bool:
	var initial := load("res://water/v2/swell.res")
	for i in strip_count:
		var surface := PackedFloat64Array(initial.get_meta("surface_%d"%i))
		var flow := PackedFloat64Array(initial.get_meta("flow_%d"%i))
		if not _strips[i].reset(0.0,surface,flow): return false
	tick = initial.get_meta("tick")
	return step() # populate both samples used for material velocity


func step() -> bool:
	if _strips.size() != strip_count:
		return false
	var t := (tick+1)*step_seconds
	var ramp := smoothstep(0.0, PERIOD*0.72, t)
	for i in strip_count:
		var wave := _incident(i,Z0,t,ramp)
		if not _strips[i].prepare_step(wave, _u_scale[i]*wave):
			for strip in _strips:
				strip.discard_step()
			return false
	_stage_reentries()
	for strip in _strips:
		strip.commit_step()
	tick += 1
	for i in range(_reentries.size()-1,-1,-1):
		_reentries[i].age += step_seconds
		if _reentries[i].age >= _reentries[i].duration:
			_reentries.remove_at(i)
	return true


func _incident(i: int, z: float, t: float, ramp: float) -> float:
	var x := X0 + spacing * i
	var phase := _k[i] * ((z-Z0)*cos(OBLIQUITY) - x*sin(OBLIQUITY)) - t*TAU/PERIOD
	return 0.5*HEIGHT * ramp * sin(phase)


## (surface height, flow towards land, column depth, actual bed height).
func face_at(x: float, z: float) -> Vector4:
	return _face_at(x,z,false)


func previous_face(x: float, z: float) -> Vector4:
	return _face_at(x,z,tick > 0)


func _face_at(x: float, z: float, previous: bool) -> Vector4:
	var bed := Bed.height(x,z)
	if _strips.is_empty() or z > Z0 + DZ*(CELLS-1):
		return Vector4(bed,0.0,0.0,bed)
	var stripe := clampf((x-X0)/spacing,0.0,strip_count-1)
	var i := mini(strip_count-2,floori(stripe))
	var w := stripe-i
	var sample := _strip_at(i,z,bed,previous).lerp(_strip_at(i+1,z,bed,previous),w)
	if plunge:
		var shaped := plunge.face(x,z,(tick-int(previous))*step_seconds,sample.x,sample.y)
		sample.x = shaped.x
		sample.y = shaped.y
	var depth := maxf(0.0,sample.x-bed)
	return Vector4(bed+depth,sample.y if depth > Hydro.WET_EPS else 0.0,depth,bed)


func _strip_at(i: int, z: float, bed: float, previous: bool) -> Vector4:
	var query := maxf(z,Z0)
	var edge: Vector4 = _strips[i].sample_previous(query) if previous else _strips[i].sample(query)
	if z >= Z0:
		return edge
	var t := (tick-int(previous))*step_seconds
	var ramp := smoothstep(0.0,PERIOD*0.72,t)
	var source := _incident(i,z,t,ramp)
	var edge_source := _incident(i,Z0,t,ramp)
	var attach := 1.0-smoothstep(0.0,TRANSITION,Z0-z)
	var elevation := source + attach*(edge.x-edge_source)
	var u := _u_scale[i]*source + attach*(edge.y-_u_scale[i]*edge_source)
	return Vector4(elevation,u,maxf(0.0,elevation-bed),bed)


func break_hint(x: float) -> float:
	if _strips.is_empty():
		return NAN
	var stripe := clampf((x-X0)/spacing,0.0,strip_count-1)
	var i := mini(strip_count-2,floori(stripe))
	return lerpf(_hints[i],_hints[i+1],stripe-i)


## Mesh batches read each transect only once per row. Caller can cache the
## analytic bed for fixed vertices while the physical surface advances.
func render_row(xs_world: PackedFloat64Array, z: float, beds: PackedFloat64Array,
		offset: int = 0) -> PackedVector2Array:
	var output := PackedVector2Array()
	output.resize(xs_world.size())
	render_row_into(xs_world, z, beds, offset, output)
	return output


## Scratch is render-only on the main thread; never aliases committed strips.
func render_row_into(xs_world: PackedFloat64Array, z: float, beds: PackedFloat64Array,
		offset: int, output: PackedVector2Array) -> bool:
	var count := xs_world.size()
	if output.size() != count:
		return false
	var wet_row := not _strips.is_empty() and z <= Z0 + DZ*(CELLS-1)
	var t := tick * step_seconds
	if wet_row:
		_prepare_render_columns(xs_world)
		var ramp := smoothstep(0.0, PERIOD*0.72, t)
		if z < Z0:
			_prepare_render_incident(t, ramp)
		_sample_render_transects(z, t, ramp)
	var cached := offset >= 0 and beds.size() >= offset+count
	var weight := plunge.weight_at(z) if plunge else 0.0
	for j in count:
		var x := xs_world[j]
		var bed := beds[offset+j] if cached else Bed.height(x,z)
		var water := bed
		if wet_row:
			var i := _render_strip[j]
			water = lerpf(_render_heights[i],_render_heights[i+1],_render_blend[j])
		if plunge:
			# Zero-weight rows keep the same float-lane rounding as face().
			water = plunge.face(x,z,t,water,0.0,weight,true).x if weight > 0.0 else Vector2(water,0.0).x
		var depth := maxf(0.0,water-bed)
		output[j] = Vector2(bed+depth,depth)
	return true


func _prepare_render_columns(xs_world: PackedFloat64Array) -> void:
	var count := xs_world.size()
	if _render_xs != xs_world:
		_render_xs = xs_world.duplicate()
		_render_strip.resize(count)
		_render_blend.resize(count)
		for j in count:
			var stripe := clampf((xs_world[j]-X0)/spacing,0.0,strip_count-1)
			var i := mini(strip_count-2,floori(stripe))
			_render_strip[j] = i
			_render_blend[j] = stripe-i


func _prepare_render_incident(t: float, ramp: float) -> void:
	_render_edge_delta.resize(strip_count)
	for i in strip_count:
		_render_edge_delta[i] = _strips[i].surface_between(0,0.0) - _incident(i, Z0, t, ramp)


func _sample_render_transects(z: float, t: float, ramp: float) -> void:
	if _render_heights.size() != strip_count:
		_render_heights.resize(strip_count)
	if z >= Z0:
		# Same float32 height as _strip_at(), without sampling momentum.
		var cell := (z-Z0)/DZ
		var ix := mini(floori(cell),CELLS-2)
		for i in strip_count:
			_render_heights[i] = _strips[i].surface_between(ix,cell-ix)
	else:
		var attach := 1.0 - smoothstep(0.0, TRANSITION, Z0 - z)
		for i in strip_count:
			var source := _incident(i, z, t, ramp)
			_render_heights[i] = Vector2(source + attach*_render_edge_delta[i], 0.0).x


## The same row sampler in a batch: prepare incident heights by row, then
## follow each column through its packets. Consecutive samples hit the
## wave's existing column/packet cache, even when its dictionary is full.
func render_atlas_into(xs: PackedFloat64Array, zs: PackedFloat64Array, beds: PackedFloat64Array,
		output: PackedVector2Array) -> bool:
	var m := xs.size()
	var n := zs.size()
	if output.size() != m*n or beds.size() != output.size():
		return false
	var t := tick * step_seconds
	_prepare_render_columns(xs)
	_render_background.resize(m*n)
	_render_weights.resize(n)
	var ramp := smoothstep(0.0, PERIOD*0.72, t)
	if not _strips.is_empty():
		_prepare_render_incident(t, ramp)
	for iz in n:
		var z := zs[iz]
		var offset := iz*m
		var wet_row := not _strips.is_empty() and z <= Z0 + DZ*(CELLS-1)
		_render_weights[iz] = plunge.weight_at(z) if plunge else 0.0
		if wet_row:
			_sample_render_transects(z, t, ramp)
			for ix in m:
				var lane := _render_strip[ix]
				_render_background[offset+ix] = lerpf(_render_heights[lane], _render_heights[lane+1], _render_blend[ix])
		else:
			for ix in m:
				_render_background[offset+ix] = beds[offset+ix]
	if plunge:
		for ix in m:
			plunge.render_column_into(xs[ix],t,zs,_render_weights,_render_background,beds,output,ix,m)
	else:
		for k in output.size():
			var depth:=maxf(0.0,_render_background[k]-beds[k])
			output[k]=Vector2(beds[k]+depth,depth)
	return true


## Consume the sheet's measured downward reentry signal. The bulk already
## accounts for its water, so do not pour the estimated volume back as mass.
## Convert impulse to an effective paired momentum exchange over several ticks.
func queue_reentry(point: Vector3, incident_velocity: Vector3, spread_m: float,
		impulse_ns: float, travel_age_s: float) -> bool:
	if not point.is_finite() or not incident_velocity.is_finite() or incident_velocity.y >= -0.30 			or not is_finite(spread_m) or spread_m <= 0.0 or not is_finite(impulse_ns) or impulse_ns <= 0.0 			or not is_finite(travel_age_s) or travel_age_s < 0.0 or _reentries.size() >= MAX_REENTRIES 			or point.x < X0 or point.x > X0+spacing*(strip_count-1) or point.z < Z0+2.0:
		return false
	var face := face_at(point.x,point.z)
	if face.z < 0.08 or absf(point.y-face.x) > 0.12:
		return false
	var p := ReentryPulse.new()
	p.x=point.x
	p.z=point.z
	p.radius=clampf(spread_m,0.28,1.8)
	p.jet_u=clampf(incident_velocity.z,-6.0,9.0)
	p.down=clampf(-incident_velocity.y,0.30,8.0)
	p.area=minf(impulse_ns,3000.0)/(REENTRY_DENSITY*p.down*spacing)
	p.duration=0.16+0.12*p.radius
	_reentries.append(p)
	return true


func _stage_reentries() -> void:
	for p in _reentries:
		var s := clampf((p.x-X0)/spacing,0.0,strip_count-1)
		var i := mini(strip_count-2,floori(s))
		var w := s-i
		var progress := clampf(p.age/p.duration,0.0,1.0)
		var after := clampf((p.age+step_seconds)/p.duration,0.0,1.0)
		# Integral of the linearly decaying normalized pulse.
		var impulse_share := (after-progress)*(2.0-after-progress)
		var radius := p.radius+sqrt(2.0*maxf(0.0,reentry_mixing_m2_s)*p.age)
		var nu := clampf(reentry_mixing_m2_s,0.0,1.5)*(1.0-progress)
		var z := p.z+0.35*p.age*p.jet_u
		if w<0.999:
			_strips[i].stage_reentry(z,radius,p.jet_u,p.area*impulse_share*(1.0-w),nu*(1.0-w),p.down)
		if w>0.001:
			_strips[i+1].stage_reentry(z,radius,p.jet_u,p.area*impulse_share*w,nu*w,p.down)


## Used by the many geometric root queries from the breaking sheet. Match
## face_at() height and its wet/dry clamp, without reconstructing the flow.
func surface_at(x: float,z: float, known_bed := NAN) -> float:
	var bed := Bed.height(x,z) if is_nan(known_bed) else known_bed
	if _strips.is_empty() or z>Z0+DZ*(CELLS-1):
		return Vector2(bed,0.0).x
	var s := clampf((x-X0)/spacing,0.0,strip_count-1)
	var i := mini(strip_count-2,floori(s))
	var w := s-i
	var t := tick*step_seconds
	var y0: float
	var y1: float
	if z >= Z0:
		var cell := (z-Z0)/DZ
		var ix := mini(floori(cell),CELLS-2)
		y0 = _strips[i].surface_between(ix,cell-ix)
		y1 = _strips[i+1].surface_between(ix,cell-ix)
	else:
		var ramp := smoothstep(0.0,PERIOD*0.72,t)
		var attach := 1.0-smoothstep(0.0,TRANSITION,Z0-z)
		y0 = _offshore_surface(i,z,t,ramp,attach)
		y1 = _offshore_surface(i+1,z,t,ramp,attach)
	# Match the float32 lanes of the bulk sampler before shaping and clamping.
	var bulk := Vector2(y0,0.0).lerp(Vector2(y1,0.0),w).x
	var y := plunge.face(x,z,t,bulk,0.0,-1.0,true).x if plunge else bulk
	return Vector2(bed+maxf(0.0,y-bed),0.0).x


func _offshore_surface(i: int,z: float,t: float,ramp: float,attach: float) -> float:
	var edge: float = _strips[i].surface_between(0,0.0)
	return _incident(i,z,t,ramp) + attach*(edge-_incident(i,Z0,t,ramp))


# The lip material needs both lanes, with the same float-lane height as
# surface_at(). Share its bed sample instead of surveying the reef twice.
func surface_contact(p: Vector3) -> Vector2:
	var bed := Bed.height(p.x,p.z)
	var surface := surface_at(p.x,p.z,bed)
	return Vector2(p.y-surface,maxf(0.0,surface-bed))
