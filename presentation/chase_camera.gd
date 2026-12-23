extends Camera3D
## World-up chase rig; reads the rider's trajectory and the shared field, never writes either.
## reset_chase() is for teleports. Ordinary state changes only move the spring goals.

const OPEN_SURF_BOOM := 1.10
const MIN_ZOOM := .55
const MAX_ZOOM := 3.0
var _arcade_framing := false
var _punch := 0.0 # Brief extra lens degrees on takeoff and touchdown.
var _zoom_goal := 1.0
var _zoom := 1.0
var _yaw := 0.0
var _spring_speed := Vector3.ZERO
var _last_target := Vector3.ZERO
var _focus_speed := Vector3.ZERO
var _focus := Vector3.ZERO
var _tube := 0.0
var probe_open_swells := false
var _set_size := 0.0
var _set_goal := 0.0
var _set_probe_in := 0.0
var _wall := Vector3.UP
var _bank_side := 0.0
var _initialised := false
var _height_sampler: Callable
var _shell_sampler: Callable
var _roof_sampler: Callable
var _roof_pitch := 0.0
var _roof_fov := 0.0
var _roof_mix := 0.0
var _roof_hold := 0.0
var _body := Vector3.ZERO
var _has_body := false
var _avoid_mix := 0.0
var _avoid_hold := 0.0
var _forecast_in := 0.0
var _forecast_danger := false
var _was_wiping_out := false
var _remount_view_for := 0.0
var _free_eye := Vector3.ZERO
var _last_pivot := Vector3.ZERO
var _contour := Vector3.RIGHT


func _ready() -> void:
	near = 0.055
	far = 1400.0
	keep_aspect = Camera3D.KEEP_HEIGHT
	top_level = true

## Distance preference from pause. Only advance() moves the live rig: changing
## the menu while frozen never teleports the eye or rotates steering axes.
func set_zoom_factor(value:float)->void:
	if is_finite(value):
		_zoom_goal=clampf(value,MIN_ZOOM,MAX_ZOOM)

func punch(degrees: float) -> void:
	_punch = maxf(_punch, degrees)

func set_arcade_framing(enabled: bool) -> void:
	_arcade_framing = enabled

# An orbit around a closing lip changes the shot, not the thumb's steering axes.
func steering_heading() -> Vector3:
	if not _arcade_framing or not _has_body:
		return -global_basis.z
	var to_body := _body-_free_eye
	return _flat(to_body+(_focus-_body).limit_length(to_body.length()*.16))

func set_wave_context(tube: float, surface_normal: Vector3) -> void:
	_tube = clampf(tube,0.0,1.0)
	_wall = surface_normal

## Optional surface-floor probe. The game supplies its *existing* world function, including epoch.
func set_surface_height(sampler: Callable) -> void:
	_height_sampler = sampler

## World-space points, sphere radius and prediction seconds against the *same* moving shell as the rider.
func set_shell_probe(sampler: Callable) -> void:
	_shell_sampler = sampler

func set_tube_roof(sampler: Callable) -> void:
	_roof_sampler = sampler

func set_rider_anchor(centre: Vector3) -> void:
	_body = centre
	_has_body = true

func reset_chase(target_position: Vector3, heading: Vector3 = Vector3.FORWARD, state: StringName = &"walk") -> void:
	var direction := _flat(heading)
	if direction.is_zero_approx():
		direction = Vector3.FORWARD
	_yaw = atan2(-direction.x,-direction.z)
	_bank_side = 0.0
	_zoom=_zoom_goal
	_set_size=0.0
	_set_goal=0.0
	_set_probe_in=0.0
	_avoid_mix = 0.0
	_avoid_hold=0.0
	_forecast_in=0.0
	_forecast_danger=false
	_roof_mix=0.0
	_roof_hold=0.0
	_was_wiping_out = state == &"wipeout"
	_remount_view_for = 0.0
	_last_target = target_position
	_last_pivot = _body if _has_body else target_position+Vector3.UP*.88
	_spring_speed = Vector3.ZERO
	_focus_speed = Vector3.ZERO
	var shot := _composition(target_position,direction,Vector3.ZERO,state,0.0)
	global_position = shot[0]
	_free_eye=global_position
	_focus = shot[1]
	fov = shot[2]
	_initialised = true
	_point_at_focus(INF, _look_allowance(state))

func advance(delta: float, target_position: Vector3, velocity: Vector3, state: StringName, heading: Vector3) -> void:
	if not _initialised or _last_target.distance_squared_to(target_position) > 324.0:
		reset_chase(target_position,heading,state)
	if delta <= 0.0:
		return
	var dt := minf(delta,0.1)
	_punch = move_toward(_punch,0.0,14.0*dt)
	var wiping_out := state == &"wipeout"
	_remount_view_for = maxf(0.0,_remount_view_for-dt)
	if _was_wiping_out and not wiping_out: _remount_view_for = 0.18
	_was_wiping_out = wiping_out
	var speed := Vector2(velocity.x,velocity.z).length()
	var direction := _flat(heading)
	var travel := _flat(velocity)
	# Arcade follows where the surfer is going, so carves read on screen and an
	# aerial 360 does not spin the whole view.
	var riding := _arcade_framing and (state==&"surf" or state==&"air")
	if riding and not travel.is_zero_approx():
		direction = travel if state==&"air" or direction.is_zero_approx() else travel.lerp(direction,0.35).normalized()
	if direction.is_zero_approx():
		direction = travel if not travel.is_zero_approx() else Vector3(-sin(_yaw),0,-cos(_yaw))
	# Sliding never rotates the lens through the surfer or flips a camera on a cutback.
	if not riding and not travel.is_zero_approx() and direction.dot(travel) > -0.15:
		direction = direction.lerp(travel,smoothstep(1.0,8.0,speed)*0.34).normalized()
	var goal_yaw := atan2(-direction.x,-direction.z)
	var difference := angle_difference(_yaw,goal_yaw)
	var yaw_step := difference * (1.0-exp(-(4.6 if riding else 3.8)*dt))
	var yaw_limit := (2.6 if riding else 1.82)*dt
	_yaw += clampf(yaw_step,-yaw_limit,yaw_limit)
	var forward := Vector3(-sin(_yaw),0,-cos(_yaw))
	var right := forward.cross(Vector3.UP)
	_bank_side = lerpf(_bank_side,clampf(_wall.dot(right)*1.8,-1,1),1.0-exp(-2.2*dt))
	_zoom=move_toward(_zoom,lerpf(_zoom,_zoom_goal,1.-exp(-3.3*dt)),.95*dt)
	_read_set(dt,target_position,state)
	var shot := _composition(target_position,forward,velocity,state,speed)
	var p: Vector3 = shot[0]
	var aim: Vector3 = shot[1]
	var pivot: Vector3 = _body if _has_body else target_position+Vector3.UP*.88
	var carried_eye := global_position + (pivot - _last_pivot)
	_last_pivot = pivot
	var track_shell := (probe_open_swells or not _arcade_framing or _tube > .02 or _avoid_mix > .02 or _avoid_hold > 0.0) and _shell_sampler.is_valid() and (state==&"surf" or state==&"swim" or state==&"air")
	var side_eye := p
	if track_shell:
		# A lip can start *at* the rider. Retracting alone would produce a first-person cut.
		# Evaluate the requested shot ahead of this moment; move around the wave along its contour.
		var travel_hint := travel if not travel.is_zero_approx() else forward
		var tangent := Vector3(_wall.z,0,-.25*_wall.x).normalized()
		# When approaching perpendicular to shore there is no left/right travel signal;
		# use the positive-X peeling direction until a deliberate alongshore course is established.
		var along := -1.0 if travel_hint.x < -.46 else 1.0
		if absf(_wall.z)<.10:
			tangent = Vector3.RIGHT*along
		elif tangent.x*along<0:
			tangent=-tangent
		if _avoid_mix<.10 or tangent.dot(_contour)>0.0:
			_contour=tangent
		var side_offset:Vector3 = -_contour*(3.05+3.3*_set_size) + Vector3.UP*(.65+.80*_set_size) + Vector3.BACK*1.05
		side_eye = pivot + side_offset*_zoom
		var horizon := .86
		var look_shift := velocity*horizon
		look_shift.y=clampf(look_shift.y,-.18,.85)
		var raised := look_shift + Vector3.UP*.52
		# A fast curtain can pass completely between the present and horizon.
		# Predict the slow-moving shoulder at 8 Hz on the sandbox rig; keep
		# the actual chest-to-lens check below on every physics tick.
		_forecast_in -= dt
		if not _arcade_framing or _forecast_in <= 0.0:
			_forecast_in = .125
			var approaching := bool(_shell_sampler.call(pivot+Vector3.UP*.28,.42,.3))
			_forecast_danger = approaching or _unobstructed(pivot,p,0.0,.22)<.97 or _unobstructed(pivot+look_shift,p+look_shift,horizon,.41)<.97 or _unobstructed(pivot+raised,p+raised,horizon,.33)<.97
		var danger := _forecast_danger
		if danger: _avoid_hold=.72
		else: _avoid_hold=maxf(0.0,_avoid_hold-dt)
		var protect := danger or _avoid_hold>0 or _tube>.22
		var dest := float(protect)
		var gain := 4.8 if protect else 1.65
		var goal := lerpf(_avoid_mix,dest,1.0-exp(-gain*dt))
		_avoid_mix=move_toward(_avoid_mix,goal,2.1*dt)
		aim = aim.lerp(pivot+_contour*.48,_avoid_mix*.92)
	else:
		_avoid_mix=0.0
		_avoid_hold=0.0
		_forecast_in=0.0
	# Analytic critical damping with independent vertical inertia filters short chop.
	# Carry most horizontal travel, then damp the relative error. A stationary-target
	# spring alone accumulates metres of lag in a fast, narrow barrel.
	var shift := target_position-_last_target
	_last_target = target_position
	var carry_horizontal := lerpf(.84,.98,_tube)
	var carried := Vector3(shift.x*carry_horizontal,shift.y*(.92 if state==&"air" else lerpf(.23,.82,_set_size)),shift.z*carry_horizontal)
	var baseline := _free_eye+carried
	_focus += Vector3(shift.x*.90,shift.y*(.95 if state==&"air" else lerpf(.38,.86,_set_size)),shift.z*.90)
	var hp := _step_spring(baseline,_spring_speed,p,6.8,dt)
	var vp := _step_spring(baseline,_spring_speed,p,8.0 if state==&"air" else 4.7,dt)
	_free_eye = Vector3(hp[0].x,vp[0].y,hp[0].z)
	global_position = _free_eye.lerp(side_eye,_avoid_mix)
	_spring_speed = Vector3(hp[1].x,vp[1].y,hp[1].z)
	if _height_sampler.is_valid():
		var floor_y := float(_height_sampler.call(Vector2(global_position.x,global_position.z)))
		var clearance := lerpf(0.33,0.19,_tube)
		if global_position.y < floor_y+clearance:
			global_position.y = floor_y+clearance
			_spring_speed.y = maxf(_spring_speed.y,0.0)
	if track_shell:
		var ratio := _unobstructed(pivot,global_position,0.0,.16)
		if ratio<.999:
			var diff := global_position-pivot
			var possible := pivot.lerp(global_position,ratio)
			if possible.distance_to(pivot)<1.85:
				# Prefer a side view that keeps the board legible. Test low/mid alternatives before retracting.
				var best := possible
				var score := 19.0
				for desired in [side_eye,side_eye-Vector3.UP*.39,pivot+diff.rotated(Vector3.UP,-.55),pivot+diff.rotated(Vector3.UP,.55),pivot+diff.rotated(Vector3.UP,-1.05),pivot+diff.rotated(Vector3.UP,1.05)]:
					var v: Vector3 = desired
					var rr := _unobstructed(pivot,v,0.0,.16)
					var choice := pivot.lerp(v,rr)
					var room := choice.distance_to(pivot)
					var cost := choice.distance_to(global_position)+5.0*maxf(0,1.85-room)
					if room>1.85 and cost<score:
						score=cost
						best=choice
				# When all rays start in water there is no clear boom. Keep a
				# third-person shot through the splash, never retract into the body.
				possible = best if best.distance_to(pivot) >= 1.85 else side_eye
			global_position = possible
		# Slow release is handled by the spring; correct the eye only, never roll the horizon.
	# A lip passing through the chest can obstruct every candidate. A short
	# splash across the lens is preferable to a cut through the rider.
	if track_shell or (state == &"wipeout" and not _arcade_framing):
		# A fall releases shell avoidance; keep the eye moving rather than cutting to its free boom.
		var boom := carried_eye.distance_to(pivot)
		var rate := 6.0 if state == &"wipeout" else minf(15.0, maxf(3.0, boom*4.5))
		global_position = carried_eye.move_toward(global_position,rate*dt)
		# A long arm may skim the back of a moving swell *during* the final
		# blend even when both end points were safe. Correct the lens only.
		if _zoom>1.01 and _height_sampler.is_valid():
			var floor_after:=float(_height_sampler.call(Vector2(global_position.x,global_position.z)))
			if global_position.y<floor_after+.09: global_position.y=floor_after+.09
	var af := _step_spring(_focus,_focus_speed,aim,8.5,dt)
	_focus = af[0]
	_focus_speed = af[1]
	# Fit the actual lip and board, not the theoretical crest at another station.
	# Change pitch/lens only; a rider's camera-relative steering yaw stays unchanged.
	_roof_hold = maxf(0.0,_roof_hold-dt)
	if _roof_sampler.is_valid() and _tube>.22 and state==&"surf":
		var roof := float(_roof_sampler.call(target_position.x,target_position.z))
		if is_finite(roof) and roof>target_position.y+1.5:
			var distance := maxf(.4,_flat_distance(global_position,target_position))
			var bottom := atan2(target_position.y-global_position.y,maxf(.4,distance-1.10))
			var top := atan2(roof-global_position.y,distance)
			_roof_pitch = clampf((top+bottom)*.5,deg_to_rad(-12.0),deg_to_rad(18.0))
			_roof_fov = clampf(rad_to_deg(top-bottom)+10.0,float(shot[2]),89.0)
			_roof_hold = .22
	var wants_roof := _roof_hold>0.0 and state==&"surf"
	_roof_mix=lerpf(_roof_mix,float(wants_roof),1.0-exp(-(8.0 if wants_roof else 4.0)*dt))
	var lens:=lerpf(float(shot[2]),maxf(float(shot[2]),_roof_fov),_roof_mix)
	fov = lerpf(fov,lens,1.0-exp(-(6.0 if wants_roof else 2.25)*dt))
	_point_at_focus(deg_to_rad(282.0)*dt if _remount_view_for > 0.0 else INF, _look_allowance(state))

## Fraction of the boom visible from the chest. The first sample is near the pivot; the
## radius expands towards the eye to protect its near plane without treating the rider as a wall.
func _unobstructed(pivot: Vector3, eye: Vector3, lead: float, margin: float) -> float:
	var distance := pivot.distance_to(eye)
	var count := clampi(ceili(distance/.20),4,32)
	# The sandbox breaks in broad swells. Check both ends of a sparse boom
	# and reserve the fine march for the close-range reference solver.
	if _arcade_framing: count = mini(count,6)
	for k in range(1,count+1):
		var u := float(k)/count
		var point := pivot.lerp(eye,u)
		var r := lerpf(.026,margin,sqrt(u))
		var wet_wall := bool(_shell_sampler.call(point,r,lead))
		var below := false
		if _height_sampler.is_valid() and lead<.01:
			below=point.y<float(_height_sampler.call(Vector2(point.x,point.z)))+.04
		if wet_wall or below:
			return maxf(0,u-(1.14/count)-.045/maxf(.1,distance))
	return 1.0

# Detect a physically tall face near the rider, not altitude gained from a jump.
# Sea level is world Y=0. Nearby face samples run at 5 Hz; no extra
# shell intersections, wave packet lookups or camera-relative steering changes.
func _read_set(dt:float,target:Vector3,state:StringName)->void:
	_set_probe_in -= dt
	if state not in [&"surf",&"swim",&"air"] or not _height_sampler.is_valid():
		_set_goal=0.0
		_set_probe_in=0.0
	elif _set_probe_in<=0.0:
		_set_probe_in=.20
		var point:=Vector2(target.x,target.z)
		var sampled:=float(_height_sampler.call(point))
		var uphill:=Vector2(-_wall.x,-_wall.z)
		if uphill.length_squared()>.014:
			sampled=maxf(sampled,float(_height_sampler.call(point+uphill.normalized()*11.0)))
		# The next breaker approaches this beach from negative Z. Read
		# towards open sea as well: a flat trough has no useful uphill normal.
		sampled=maxf(sampled,float(_height_sampler.call(point+Vector2.UP*17.0)))
		_set_goal=smoothstep(5.5,13.0,sampled)
	_set_size=lerpf(_set_size,_set_goal,1.0-exp(-(2.5 if _set_goal>_set_size else 1.6)*dt))

func _composition(target: Vector3, forward: Vector3, velocity: Vector3, state: StringName, speed: float) -> Array:
	var run := smoothstep(1.5,13.0,speed)
	var rear := lerpf(3.9,4.65,run)
	var height := lerpf(1.72,1.96,run)
	var lead := lerpf(0.66,1.28,run)
	var focus_height := 0.79
	var angle := lerpf(48.5,56.5,run)
	var side := 0.36+_bank_side*0.70
	if state == &"walk":
		rear = 3.65 + OPEN_SURF_BOOM*.48
		height = 1.65 + OPEN_SURF_BOOM*.12
		focus_height = 0.91
		lead = 0.47
		angle = 47.0
		side = 0.38
	elif state == &"swim":
		rear = 3.18 + OPEN_SURF_BOOM*.57
		height = 1.24 + OPEN_SURF_BOOM*.15
		focus_height = 0.39
		lead = 0.50
		angle = 48.5
	elif state == &"air":
		rear += 0.58
		height += 0.26
		focus_height += 0.06
		angle += 1.6
	elif state == &"wipeout":
		rear = 3.55
		height = 1.36
		focus_height = 0.33
		angle = 50.0
	if state == &"surf" or state == &"air":
		# See the next section of the face without changing the lens or input
		# heading; hand back to the existing tight rig inside the barrel.
		var open := 1.0-smoothstep(0.06,0.42,_tube)
		rear += OPEN_SURF_BOOM*open
		height += OPEN_SURF_BOOM*.22*open
		rear = lerpf(rear,3.05,_tube)
		height = lerpf(height,1.48,_tube)
		focus_height = lerpf(focus_height,0.78,_tube)
		lead = lerpf(lead,0.83,_tube)
		angle = lerpf(angle,62.0,_tube)
		side = lerpf(side,_bank_side*.31,_tube)
	if state in [&"surf",&"swim",&"air"]:
		# Give the pilot a little more forward water and scale, not a wide
		# spectator shot; the tighter shell-aware composition still takes over.
		var opening:=1.0-.65*_tube
		rear+=2.8*_set_size*opening
		height+=.90*_set_size*opening
	# Put the water Lúa is about to cross nearer the centre of the frame.
	# In an aerial, the aim moves toward the landing, not up with the peak.
	# Only the aim and lens change; the shell-protected eye and horizon stay put.
	var look_down := 0.0
	if _arcade_framing and (state == &"surf" or state == &"air"):
		var open := 1.0-smoothstep(.06,.42,_tube)
		lead += lerpf(.72,1.34,run)*open
		angle += lerpf(.8,2.4,run)*open
		if state == &"air":
			lead += .34*open
			look_down = (.27+.40*smoothstep(.15,4.0,-velocity.y))*open
	if _arcade_framing and (state == &"surf" or state == &"air" or state == &"wipeout"):
		# A steady, higher view from behind: room to read the next section.
		var open_rig := 1.0-smoothstep(.06,.42,_tube)
		rear += 1.1*open_rig
		height += 0.95*open_rig
		side *= 0.45
		if state == &"surf":
			var shoulder := smoothstep(.10,.60,_tube)
			side -= 6.5*shoulder
			rear += 4.5*shoulder
			height += 1.65*shoulder
	# Arcade sense of speed: wider lens when fast, step back for big air.
	if _arcade_framing and (state == &"surf" or state == &"air"):
		var open_lens := 1.0-smoothstep(.06,.42,_tube)
		angle += 7.0*run*open_lens
		if state == &"air":
			rear += 1.2*open_lens
			angle += 3.0*open_lens
		angle += _punch*open_lens
	var right := forward.cross(Vector3.UP)
	var pivot:=target+Vector3.UP*focus_height
	var camera_pos:=pivot+(-forward*rear+Vector3.UP*(height-focus_height)+right*side)*_zoom
	var aim := target + forward*lead + Vector3.UP*focus_height + right*(side*0.19)
	aim.y += clampf(velocity.y*0.037,-0.13,0.17)-look_down
	return [camera_pos,aim,angle]

static func _flat_distance(a:Vector3,b:Vector3)->float:
	return Vector2(a.x-b.x,a.z-b.z).length()

func _look_allowance(state: StringName) -> float:
	if not _arcade_framing or (state != &"surf" and state != &"air"):
		return .16
	# Keep the extra look-ahead off the rim of a tube and out of emergency
	# side shots; even the narrow portrait layout keeps the whole rider.
	return .16+.11*(1.0-smoothstep(.06,.42,_tube))*(1.0-_avoid_mix)

func _point_at_focus(max_turn:float=INF, look_allowance: float=.16) -> void:
	var view := _focus-global_position
	if _has_body and _shell_sampler.is_valid():
		# As the boom closes the same metre of lead can put the rider off a phone screen.
		var to_body := _body-global_position
		view = to_body + (_focus-_body).limit_length(to_body.length()*look_allowance)
	if view.length_squared()>0.01 and absf(view.normalized().y)<0.995:
		# The body rises from the water on the same tick as the remount.
		# Limit the resulting aiming change, even if the boom itself moved little.
		var desired := view.normalized()
		if _roof_mix>.001:
			var flat:=Vector3(desired.x,0,desired.z).normalized()
			var pitch:=lerpf(asin(clampf(desired.y,-1.0,1.0)),_roof_pitch,_roof_mix)
			desired=flat*cos(pitch)+Vector3.UP*sin(pitch)
		if is_finite(max_turn):
			var previous := -global_basis.z.normalized()
			var angle := previous.angle_to(desired)
			if angle > max_turn: desired = previous.slerp(desired,max_turn/angle)
		global_basis = Basis.looking_at(desired,Vector3.UP)

static func _step_spring(p: Vector3, v: Vector3, goal: Vector3, w: float, dt: float) -> Array[Vector3]:
	var d := p-goal
	var j := v+w*d
	var decay := exp(-w*dt)
	return [goal+(d+j*dt)*decay,(v-w*j*dt)*decay]

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x,0,v.z).normalized()
