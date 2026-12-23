extends Node3D
## Deterministic two-batch visualising pool. No autonomous particles, realtime clock or compute.
## Producers supply already-integrated dissipated J and the rider's real wet contact at the fixed tick.
enum Kind { CREST, RAIL, WHITEWATER, WAKE }
enum FoamPool { ORDINARY, DISTANT_CONTACT, LOCAL_CONTACT }

const DROP_SHADER := preload("res://water/v2/spray_drop.gdshader")
const FOAM_SHADER := preload("res://water/v2/spray_foam.gdshader")
const POOL := [72, 32, 38, 56]
const START := [0, 72, 104, 142]
const CAPACITY := 198
const SOURCE_CAP := 24
const CREST_RATE := 98.0
const REENTRY_SOURCE_CAP := 16
const REENTRY_RESERVE := 16 # carved out of WHITEWATER, not an extra batch or allocation
const REENTRY_DISTANT_SLOTS := 4
const REENTRY_LOCAL_M_SQ := 36.0 # within six metres of the board
const REENTRY_MAX_TICK := 3
const MARK_IMPULSE_NS := 17.0
const POWER_SCALE_W := 93000.0
const STATION_M := 0.34
const RAIL_STATION_M := 0.47
const GRAVITY := 9.81
const STRIDE := 16

class Fleck:
	var kind := 0
	var alive := false
	var position := Vector3.ZERO
	var drift := Vector3.ZERO
	var flow := Vector3.ZERO
	var normal := Vector3.UP
	var direction := Vector3.FORWARD
	var seed := 0.0
	var variant := 0.0
	var age := 0.0
	var life := 0.0
	var radius := 0.0
	var extent := 0.0
	var strength := 0.0
	var waterline := 0.0
	var reentry := false

class WetContact:
	var point := Vector3.ZERO
	var incident := Vector3.ZERO
	var relative := Vector3.ZERO
	var spread := 0.0
	var impulse := 0.0
	var flight := 0.0
	var local_contact := false
	var weight := 0.0

var pixel_art := false
var linea := false
var _height_fn: Callable
var _flow_fn: Callable
var _particles: Array[Fleck] = []
var _rng := RandomNumberGenerator.new()
var _source_points := PackedVector3Array()
var _source_flows := PackedVector3Array()
var _source_joules := PackedFloat32Array()
var _source_priority := PackedFloat32Array()
var _source_weights := PackedFloat32Array()
var _source_count := 0
var _crest_credit := 0.0
var _reentries: Array[WetContact] = []
var _reentry_count := 0
var _reentry_spawned := 0
var _reentry_peak_tick := 0
var _wake_credit := 0.0
var _rail_credit := 0.0
var _side := 1.0
var _board_set := false
var _last_board := Vector3.ZERO
var _continuity := 0
var _frame := 0
var _spawned := PackedInt32Array([0,0,0,0])
var _peak_crest_tick := 0
var _rejected_sources := 0
var _drop: MultiMesh
var _foam: MultiMesh
var _drop_buffer := PackedFloat32Array()
var _foam_buffer := PackedFloat32Array()
var _draw_instances := Vector2i.ZERO

## height_at(x: float,z: float) -> float (non-finite if dry); flow_at(x,z) -> Vector3 m/s.
## Closures sample the same world tick/coordinates as the wave mesh, not a local timeline.
func configure_water(height_at: Callable, flow_at: Callable = Callable()) -> void:
	_height_fn = height_at
	_flow_fn = flow_at

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_initialise()

func _initialise() -> void:
	if not _particles.is_empty():
		return
	_rng.seed = 152950861
	_source_points.resize(SOURCE_CAP)
	_source_flows.resize(SOURCE_CAP)
	_source_joules.resize(SOURCE_CAP)
	_source_priority.resize(SOURCE_CAP)
	_source_weights.resize(SOURCE_CAP)
	for j in REENTRY_SOURCE_CAP:
		_reentries.append(WetContact.new())
	for kind in POOL.size():
		for i in POOL[kind]:
			var p := Fleck.new()
			p.kind = kind
			_particles.append(p)
	var quad := QuadMesh.new()
	quad.size = Vector2(2,2)
	var skin := PlaneMesh.new()
	skin.size = Vector2(2,2)
	_drop = _batch(quad,DROP_SHADER,"Ballistic droplets",POOL[Kind.CREST]+POOL[Kind.RAIL])
	_foam = _batch(skin,FOAM_SHADER,"Surface foam",POOL[Kind.WHITEWATER]+POOL[Kind.WAKE])
	_drop_buffer.resize(_drop.instance_count*STRIDE)
	_foam_buffer.resize(_foam.instance_count*STRIDE)

func _batch(mesh: PrimitiveMesh, shader: Shader, label: String, count: int) -> MultiMesh:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("pixel_art",pixel_art)
	if shader == FOAM_SHADER: material.set_shader_parameter("linea",linea)
	mesh.material = material
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.multimesh = mm
	add_child(node)
	return mm

## Queue one measured break sample. J is energy dissipated since the previous fixed tick (not W).
## Keep highest nearby energy if the queue fills, so a distant storm cannot starve this wave.
func emit_break(point: Vector3, flow: Vector3, dissipation_j: float) -> void:
	if not point.is_finite() or not flow.is_finite() or not is_finite(dissipation_j) or dissipation_j <= 0.0:
		return
	_initialise()
	var slot := _source_count
	var joules := minf(dissipation_j,1.0e8)
	var priority := joules*_proximity(point,_last_board) if _board_set else joules
	if priority<=0.0:
		return
	if slot == SOURCE_CAP:
		_rejected_sources += 1
		slot = 0
		for i in range(1,SOURCE_CAP):
			if _source_priority[i] < _source_priority[slot]:
				slot = i
		if priority <= _source_priority[slot]:
			return
	else:
		_source_count += 1
	_source_points[slot] = point
	_source_flows[slot] = flow.limit_length(22.0)
	_source_joules[slot] = joules
	_source_priority[slot] = priority

## Real curtain re-entry only. incident is global m/s, spread is metres, impulse
## is normal N·s already measured by the crest, and flight is seconds of aeration.
## A first-contact episode may deposit foam. Never call this per frame for decorative whitewater.
func emit_reentry(point: Vector3, incident: Vector3, spread_m: float, impulse_ns: float, travel_age_s: float) -> void:
	if not point.is_finite() or not incident.is_finite() or not is_finite(spread_m) or not is_finite(impulse_ns) or not is_finite(travel_age_s) or impulse_ns<=0.0 or spread_m<=0.0 or travel_age_s<0.0:
		return
	_initialise()
	var priority := impulse_ns*_proximity(point,_last_board) if _board_set else impulse_ns
	if _board_set and _flat(point-_last_board).length_squared() <= REENTRY_LOCAL_M_SQ:
		priority*=4.0 # keep enough nearby sources when the whole crest strikes in one tick
	if priority<=0.0:
		return
	var slot := _reentry_count
	if slot>=REENTRY_SOURCE_CAP:
		slot=0
		for i in range(1,REENTRY_SOURCE_CAP):
			if _reentries[i].weight < _reentries[slot].weight:
				slot=i
		if priority<=_reentries[slot].weight:
			return
	else:
		_reentry_count+=1
	var packet := _reentries[slot]
	packet.point=point
	packet.incident=incident.limit_length(28.0)
	packet.spread=clampf(spread_m,.16,3.8)
	packet.impulse=minf(impulse_ns,12000.0)
	packet.flight=minf(travel_age_s,2.4)
	packet.weight=priority

## Call once per fixed update, after the rider and field. Zero dt is a true no-op on pause.
## Bump continuity_id on respawn/teleport (only board trails are cleared, not ocean weather).
func step(dt: float, board_position: Vector3, board_velocity: Vector3, planing: float, continuity_id: int) -> void:
	if not is_finite(dt) or dt <= 0.0 or not board_position.is_finite() or not board_velocity.is_finite():
		return
	_initialise()
	var safe_dt := minf(dt,.09)
	_frame += 1
	var before := _spawned[Kind.CREST]
	var travel := _flat(board_position-_last_board)
	var plausible := maxf(.58,_flat(board_velocity).length()*safe_dt*2.3+.16)
	var jumped := not _board_set or continuity_id != _continuity or travel.length_squared() > plausible*plausible
	if jumped:
		_clear_board_trail()
	_step_flecks(safe_dt)
	_break_flux(safe_dt,board_position)
	_reentry_flux(board_position)
	if not jumped:
		_board_path(board_position,board_velocity,travel,clampf(planing,0.0,1.0) if is_finite(planing) else 0.0)
	_board_set = true
	_last_board = board_position
	_continuity = continuity_id
	_peak_crest_tick = maxi(_peak_crest_tick,_spawned[Kind.CREST]-before)
	_publish()

func _clear_board_trail() -> void:
	_wake_credit = 0.0
	_rail_credit = 0.0
	_side = 1.0
	for kind in [Kind.RAIL, Kind.WAKE]:
		for i in range(START[kind],START[kind]+POOL[kind]):
			_particles[i].alive = false

func _break_flux(dt: float, focus: Vector3) -> void:
	if _source_count == 0:
		# Fractions don't accumulate across a quiet period and are never emitted with no event.
		_crest_credit *= exp(-4.2*dt)
		return
	var total := 0.0
	for i in _source_count:
		var point := _source_points[i]
		var floor_y := _water_y(point)
		var below := floor_y-point.y
		var valid := is_finite(floor_y) and below < .16
		var weight := _source_joules[i]*_proximity(point,focus) if valid else 0.0
		_source_weights[i] = weight
		total += weight
	if total > .001:
		_crest_credit += dt*CREST_RATE*(1.0-exp(-total/(dt*POWER_SCALE_W)))
		var count := floori(_crest_credit)
		_crest_credit -= count
		for j in count:
			var id := _weighted(_source_weights,total)
			var point := _source_points[id]
			var flow := _source_flows[id]
			# One bead represents a cluster; packet origin is still on the actual lip.
			var drift := Vector3(_rng.randf_range(-.87,.87),_rng.randf_range(1.35,3.55),_rng.randf_range(-.65,.43))
			_drop_at(Kind.CREST,point,flow*.47+drift,0.78)
	_source_count = 0

func _reentry_flux(focus: Vector3) -> void:
	if _reentry_count==0:
		return
	var near_total := 0.0
	var distant_total := 0.0
	for i in _reentry_count:
		var packet := _reentries[i]
		var floor_y := _water_y(packet.point)
		packet.weight=0.0
		if not is_finite(floor_y) or absf(packet.point.y-floor_y)>.19:
			continue # no floating turbulence: that would paint a seam that hasn't arrived
		packet.relative=packet.incident-_water_flow(packet.point)
		var approaching := -packet.relative.dot(_normal(packet.point,floor_y))
		if approaching<=.12:
			continue
		packet.weight=packet.impulse*_proximity(packet.point,focus)*smoothstep(.12,1.02,approaching)
		packet.local_contact=_flat(packet.point-focus).length_squared()<=REENTRY_LOCAL_M_SQ
		if packet.local_contact:
			near_total+=packet.weight
		else:
			distant_total+=packet.weight
	var before := _reentry_spawned
	_emit_reentry_group(near_total,REENTRY_MAX_TICK,true)
	_emit_reentry_group(distant_total,REENTRY_MAX_TICK-(_reentry_spawned-before),false)
	_reentry_peak_tick=maxi(_reentry_peak_tick,_reentry_spawned-before)
	_reentry_count=0

func _emit_reentry_group(total: float, limit: int, local_contact: bool) -> void:
	if total<=.02 or limit<=0:
		return
	var count := mini(limit,ceili(total/MARK_IMPULSE_NS))
	for j in count:
		# Stratified by measured impulse, then jitter within the physical contact width.
		var cursor := total*(float(j)+_rng.randf())/float(count)
		for i in _reentry_count:
			var packet := _reentries[i]
			if packet.weight<=0.0 or packet.local_contact!=local_contact:
				continue
			cursor-=packet.weight
			if cursor<=.00001:
				_reentry_mark(packet)
				break

func _reentry_mark(packet: WetContact) -> void:
	var direction := _flat(packet.relative).normalized()
	if direction.length_squared()<.01:
		direction=Vector3.BACK
	var cross := Vector3(-direction.z,0,direction.x)
	var j := _rng.randf()+_rng.randf()-1.0
	var at := packet.point+cross*j*packet.spread*.43+direction*_rng.randf_range(.025,.16)
	# On the scale of a measured station rather than a whole wave on one spot.
	var power := smoothstep(1.0,22.0,packet.impulse)
	var aerated := smoothstep(.10,.82,packet.flight)
	var group := FoamPool.LOCAL_CONTACT if packet.local_contact else FoamPool.DISTANT_CONTACT
	var p := _mark(Kind.WHITEWATER,at,direction+cross*j*.72,.45+.55*power,group)
	if p==null:
		return
	p.variant=lerpf(.10,.36,p.seed)
	p.radius*=lerpf(.90,2.50,power)*lerpf(.94,1.51,smoothstep(.24,2.24,packet.spread))
	p.extent=p.radius*lerpf(1.05,1.86,aerated)
	p.life*=lerpf(.88,1.08,aerated)
	# Opposite side impulses decay into the sampled bulk current, leaving a broken plume.
	p.drift=_flat(packet.relative).limit_length(lerpf(.52,1.32,power))+cross*j*(.33+.61*aerated)

func _weighted(weights: PackedFloat32Array, total: float) -> int:
	var cursor := _rng.randf()*total
	for i in _source_count:
		cursor -= weights[i]
		if weights[i]>0.0 and cursor<=0.0:
			return i
	# Float32 quotas can round the cumulative end slightly below the precise total.
	for i in range(_source_count-1,-1,-1):
		if weights[i]>0.0:
			return i
	return 0

func _board_path(position: Vector3, velocity: Vector3, travel: Vector3, wetted: float) -> void:
	var distance := travel.length()
	if wetted < .025 or distance < .0008:
		if wetted < .025:
			_wake_credit = 0.0
			_rail_credit = 0.0
		return
	var drift := _flat(velocity-_water_flow(position))
	var speed := drift.length()
	var power := wetted*smoothstep(.65,5.6,speed)
	if power <= .015:
		return
	var face := drift.normalized()
	var rail := Vector3(-face.z,0,face.x)
	var generated := distance*power
	# A fast board planes on small wetted patches. Aerated water is optically
	# bright well before full loading; keep droplets on the original flux.
	var white := sqrt(power) if linea else power
	var spacing := .51 if linea else STATION_M
	var wake_distance := distance*white
	var old_wake := _wake_credit
	_wake_credit += wake_distance
	var wake_steps := floori(_wake_credit/spacing)
	_wake_credit -= float(wake_steps)*spacing
	for i in wake_steps:
		var u := clampf((spacing*(i+1)-old_wake)/wake_distance,0.0,1.0)
		var at := _last_board.lerp(position,u) - face*.62 + rail*.18*_side
		var mark := _mark(Kind.WAKE,at,-face+rail*.29*_side,white,FoamPool.ORDINARY,true)
		if linea and mark != null:
			# The two displaced rails spread apart behind the actual board
			# path, including during a carve. No extra emitters or probes.
			mark.drift += rail*_side*lerpf(.72,2.1,power)
		_side *= -1.0
	var old_rail := _rail_credit
	_rail_credit += generated
	var rail_steps := floori(_rail_credit/RAIL_STATION_M)
	_rail_credit -= float(rail_steps)*RAIL_STATION_M
	for i in rail_steps:
		var u := clampf((RAIL_STATION_M*(i+1)-old_rail)/generated,0.0,1.0)
		var side := 1.0 if _spawned[Kind.RAIL]%2==0 else -1.0
		var at := _last_board.lerp(position,u)-face*.32 + rail*.26*side
		var floor_y := _water_y(at)
		if not is_finite(floor_y):
			continue
		at.y = maxf(at.y,floor_y+.047)
		var out := rail*side*(.6+.18*minf(13.0,speed))-face*(.39+.10*speed)
		out += Vector3.UP*_rng.randf_range(1.10,1.58)*lerpf(.72,1.48,power)
		_drop_at(Kind.RAIL,at,_water_flow(at)*.57+out,power)

func _claim(kind: int, foam_pool := FoamPool.ORDINARY, rail_path := false) -> Fleck:
	var begin := int(START[kind])
	var end := begin+int(POOL[kind])
	var reentry := foam_pool!=FoamPool.ORDINARY
	if linea and kind==Kind.WAKE:
		# A shower settling behind the rider must not starve the live stern.
		if rail_path: end-=12
		else: begin=end-12
	if kind==Kind.WHITEWATER:
		if reentry:
			begin=end-REENTRY_RESERVE
			# The far breaker cannot fill the board's contact budget; nobody is evicted.
			if foam_pool==FoamPool.LOCAL_CONTACT:
				begin+=REENTRY_DISTANT_SLOTS
			else:
				end=begin+REENTRY_DISTANT_SLOTS
		else:
			end-=REENTRY_RESERVE
	for i in range(begin,end):
		var p := _particles[i]
		if not p.alive:
			p.alive = true
			p.age = 0.0
			p.seed = _rng.randf()
			p.reentry=reentry
			_spawned[kind] += 1
			if reentry:
				_reentry_spawned+=1
			return p
	# Don't recycle a visible puff to make space. A full pool silently sheds the incoming budget.
	return null

func _drop_at(kind: int, pos: Vector3, velocity: Vector3, power: float) -> void:
	var floor_y := _water_y(pos)
	if not is_finite(floor_y):
		return
	var p := _claim(kind)
	if p == null:
		return
	p.position = Vector3(pos.x,maxf(pos.y,floor_y+.048),pos.z)
	p.waterline = floor_y
	p.drift = velocity
	p.variant = _rng.randf() if kind == Kind.CREST else _rng.randf()*.46
	var fine := smoothstep(.47,1.0,p.variant)
	p.life = lerpf(.99,1.48,fine) if kind == Kind.CREST else .74
	p.radius = _rng.randf_range(.032,.073)*lerpf(1.0,3.4,fine) if kind == Kind.CREST else _rng.randf_range(.028,.056)
	if linea and kind == Kind.RAIL:
		p.radius *= lerpf(1.1,2.35,power)
	p.strength = power*_rng.randf_range(.55,.89)
	p.extent = fine

func _mark(kind: int, pos: Vector3, axis: Vector3, strength: float, foam_pool := FoamPool.ORDINARY, rail_path := false) -> Fleck:
	var floor_y := _water_y(pos)
	if not is_finite(floor_y):
		return null
	var p := _claim(kind,foam_pool,rail_path)
	if p == null:
		return null
	var wake := kind == Kind.WAKE
	p.position = Vector3(pos.x,floor_y,pos.z)
	p.normal = _normal(p.position,floor_y)
	p.position.y += .023/maxf(.37,p.normal.y)
	p.direction = axis.normalized() if axis.length_squared()>.001 else Vector3.FORWARD
	p.drift = p.direction*lerpf(.34,.55,p.seed)
	p.flow = _water_flow(p.position)
	p.variant = 1.0 if wake else 0.0
	p.life = lerpf(1.08,1.56,p.seed) if wake else lerpf(.86,1.66,p.seed)
	p.radius = lerpf(.125,.216,p.seed) if wake else lerpf(.15,.33,p.seed)
	p.extent = lerpf(.46,.69,p.seed) if wake else p.radius*1.16
	if linea and wake:
		p.radius *= lerpf(1.15,2.45,strength)
		p.extent *= lerpf(1.13,1.66,strength)
	p.strength = strength*lerpf(.65,.94,p.seed)
	return p

func _step_flecks(dt: float) -> void:
	# First advance old surface flecks. A new re-entry mark remains transparent at birth.
	for order in CAPACITY:
		var i: int = (order+START[Kind.WHITEWATER])%CAPACITY
		var p := _particles[i]
		if not p.alive:
			continue
		p.age += dt
		if p.age >= p.life:
			p.alive = false
			continue
		if p.kind >= Kind.WHITEWATER:
			_step_foam(p,dt,i)
		else:
			var airborne := p.position
			p.drift *= exp(-dt*lerpf(.46,2.1,p.extent))
			p.drift.y -= dt*lerpf(GRAVITY,4.4,p.extent)
			p.position += p.drift*dt
			# Ballistic work needs a physical probe close to the moving surface, not
			# on every integration step while a bead is airborne.
			if (i+_frame)%4!=0 and (p.drift.y > 0.0 or p.position.y-p.waterline>.18):
				continue
			var floor_y := _water_y(p.position)
			if not is_finite(floor_y):
				continue # airborne water over a dry shore can still fall and fade
			p.waterline = floor_y
			if p.position.y<=floor_y+.014 and p.age>.045:
				p.alive = false
				# The opaque water hides the entering bead. Only actual water crossings leave foam.
				if p.drift.y < 0.0 and airborne.y>floor_y-.09:
					var kind := Kind.WHITEWATER if p.kind==Kind.CREST else Kind.WAKE
					_mark(kind,p.position,_flat(p.drift),p.strength*.64)

func _step_foam(p: Fleck, dt: float, index: int) -> void:
	var age_slot := index+_frame
	p.drift *= exp(-dt*2.3)
	var horizontal := _flat(p.flow)*.85+p.drift
	p.position += horizontal*dt
	if age_slot%2!=0:
		# Interleave exact height probes. Between them advect along the sampled
		# tangent and add the flow's vertical component rather than holding a flat sheet.
		var slip := horizontal-_flat(p.flow)
		p.position.y += dt*(p.flow.y-p.normal.dot(slip)/maxf(.37,p.normal.y))
		return
	var floor_y := _water_y(p.position)
	if not is_finite(floor_y):
		p.strength *= exp(-dt*12.0)
		return
	if age_slot%8==0:
		p.flow = _water_flow(p.position)
		p.normal = _normal(p.position,floor_y)
	p.position.y = floor_y+.023/maxf(.37,p.normal.y)

func _water_y(p: Vector3) -> float:
	return float(_height_fn.call(p.x,p.z)) if _height_fn.is_valid() else 0.0

func _water_flow(p: Vector3) -> Vector3:
	var flow: Vector3 = _flow_fn.call(p.x,p.z) if _flow_fn.is_valid() else Vector3.ZERO
	return flow.limit_length(24.0) if flow.is_finite() else Vector3.ZERO

func _normal(position: Vector3, y: float) -> Vector3:
	var x := _water_y(position+Vector3.RIGHT*.19)-y
	var z := _water_y(position+Vector3.BACK*.19)-y
	return Vector3(-x,.19,-z).normalized() if is_finite(x) and is_finite(z) else Vector3.UP

static func _flat(p: Vector3) -> Vector3:
	return Vector3(p.x,0.0,p.z)

static func _proximity(point: Vector3, focus: Vector3) -> float:
	return 1.0-smoothstep(27.0,62.0,_flat(point-focus).length())

static func _opacity(p: Fleck) -> float:
	var t := p.age/p.life
	return p.strength*smoothstep(0.0,.045 if p.kind==Kind.WAKE else .13,t)*(1.0-smoothstep(.51,1.0,t))

func _publish() -> void:
	var visible_drops := 0
	var visible_foam := 0
	var drop_box := AABB()
	var foam_box := AABB()
	for p in _particles:
		if not p.alive:
			continue
		var spread := p.age/p.life
		if p.kind < Kind.WHITEWATER:
			var axis := p.drift.normalized() if p.drift.length_squared()>.0001 else Vector3.UP
			var span := p.radius*(1.0+spread*.65*p.extent)
			var side := axis.cross(Vector3.BACK if absf(axis.z)<.87 else Vector3.RIGHT).normalized()
			_pack(_drop_buffer,visible_drops,Basis(side*span,axis,side.cross(axis)),p)
			drop_box = AABB(p.position,Vector3.ZERO) if visible_drops==0 else drop_box.expand(p.position)
			visible_drops += 1
		else:
			var z := (p.direction-p.normal*p.direction.dot(p.normal)).normalized()
			if z.length_squared()<.01:
				z = Vector3.FORWARD
			var x := p.normal.cross(z).normalized()
			_pack(_foam_buffer,visible_foam,Basis(x*p.radius*(1.0+spread*.49),p.normal,z*p.extent),p)
			foam_box = AABB(p.position,Vector3.ZERO) if visible_foam==0 else foam_box.expand(p.position)
			visible_foam += 1
	if visible_drops>0:
		_drop.custom_aabb = drop_box.grow(.64)
		_drop.buffer = _drop_buffer
	if visible_foam>0:
		_foam.custom_aabb = foam_box.grow(1.22)
		_foam.buffer = _foam_buffer
	if visible_drops != _draw_instances.x:
		_drop.visible_instance_count = visible_drops
	if visible_foam != _draw_instances.y:
		_foam.visible_instance_count = visible_foam
	_draw_instances=Vector2i(visible_drops,visible_foam)

static func _pack(buffer: PackedFloat32Array, slot: int, b: Basis, p: Fleck) -> void:
	# MultiMesh's 3×4 row-major transform, then four custom floats. One upload per material.
	var k := slot*STRIDE
	buffer[k] = b.x.x; buffer[k+1] = b.y.x; buffer[k+2] = b.z.x; buffer[k+3] = p.position.x
	buffer[k+4] = b.x.y; buffer[k+5] = b.y.y; buffer[k+6] = b.z.y; buffer[k+7] = p.position.y
	buffer[k+8] = b.x.z; buffer[k+9] = b.y.z; buffer[k+10] = b.z.z; buffer[k+11] = p.position.z
	buffer[k+12] = _opacity(p); buffer[k+13] = p.seed; buffer[k+14] = p.variant; buffer[k+15] = 0.0

## Read-only diagnostics; optional detail allocates snapshots only for tests or capture.
func inspect(detail := false) -> Dictionary:
	var live := PackedInt32Array([0,0,0,0])
	var contact_live := 0
	var states: Array[Dictionary] = []
	for p in _particles:
		if p.alive:
			live[p.kind] += 1
			contact_live += int(p.reentry)
			if detail:
				states.append({"kind":p.kind,"position":p.position,"alpha":_opacity(p),"age":p.age,"life":p.life,"reentry":p.reentry})
	var stats := {"live":live,"spawned":_spawned.duplicate(),"draw_instances":_draw_instances,"capacity":CAPACITY,
		"meshes":get_child_count(),"peak_crest_tick":_peak_crest_tick,"rejected_sources":_rejected_sources,
		"reentry_live":contact_live,"reentry_spawned":_reentry_spawned,"reentry_peak_tick":_reentry_peak_tick}
	if detail:
		stats["particles"] = states
	return stats
