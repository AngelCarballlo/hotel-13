extends "res://rider/surf_controller.gd"
## V3 experiment. The same field that draws the open face supports the board;
## a falling lip can hit the rider, never lift the deck like a second floor.
var _on_face := 0.0
var _crush := 0.0
var _packed_field := false
var _rail_axis := Vector3.ZERO
var lip_crouch := 0.0
var rail_compression:float:
	get: return _pump_load*.55
var _lip_warning := false
var _pocket := 0.0
var _probe_at := 0.0
var _has_pocket := false
var _has_line:=false
var _line_at:=-1.
var _line:=Vector3(INF,0.,0.)
var _rail_sign:=0.
var _cut_for:=0.
var _clock:=0.
var _grip_time:=0.
var _last_touch:=Vector2.ZERO
var _upstroke_start:=Vector2.ZERO
var _upstroke_at:=-1.
var _upstroke_last:=-1.
var _flick_span:=35.

# The last strong ascent, measured along the rail. Reuse the contact normal;
# no extra wave/physics queries are needed for an automatic crest launch.
var _climb_peak := 0.0
var _climb_normal := Vector3.UP

func _steer_only_gesture() -> bool: return false

func _read_keys(dt: float) -> void:
	var previous := _key_axis
	var compass := _gesture_forward
	super._read_keys(dt)
	if _gesture.active() or _key_axis.is_zero_approx(): return
	if previous.is_zero_approx():
		# A fresh stroke starts from the new view (walking/paddling) or rail (surf).
		_rail_axis = heading
	else:
		_gesture_forward = compass

func _crest_boost(dt: float, planar: Vector3, n: Vector3) -> float:
	var climb := -n.dot(planar) / maxf(.25, n.y)
	_climb_peak = maxf(0., _climb_peak - 2.4 * dt)
	if climb >= _climb_peak:
		_climb_peak = climb
		_climb_normal = n
		return 0.
	# Only carry over a rounded face reached under forward momentum. Losing
	# speed or steering across a uniform incline does not turn it into a ramp.
	var prior_climb := -_climb_normal.dot(planar) / maxf(.25, _climb_normal.y)
	# Stay on a deliberate cutback or a face falling away below us.
	if _cut_for > 0. or velocity.y < .25 or tube_amount > .12 or _lip_warning: return 0.
	if _ride_for < .35 or planar.length_squared() < 25.: return 0.
	var carried := minf(prior_climb, _climb_peak)
	if carried < 2.4 or climb > minf(.9, carried * .32): return 0.
	return clampf(1.7 + _climb_peak * .46, 3.2, 5.)

func begin_pointer(id:int,point:Vector2,viewport_size:Vector2) -> bool:
	var began:=super.begin_pointer(id,point,viewport_size)
	if began:
		_rail_axis=heading
		_grip_time=_clock;_last_touch=point;_upstroke_at=-1.;_upstroke_last=-1.
		_flick_span=clampf(minf(viewport_size.x,viewport_size.y)*.075,26.,52.)
		_rail_sign=0.
	return began

func drag_pointer(id:int,point:Vector2)->void:
	if id!=_gesture.pointer_id:return
	var anchor:=_gesture_forward
	super.drag_pointer(id,point)
	_gesture_forward=anchor # a held thumb does not change compass as the camera turns
	var motion:=point-_last_touch
	if state==&"surf" and _clock-_grip_time>.24 and motion.y < -.8 and -motion.y > absf(motion.x)*.65:
		if _upstroke_at<0. or _clock-_upstroke_at>.18 or _clock-_upstroke_last>.085:
			_upstroke_at=_clock;_upstroke_start=_last_touch
		_upstroke_last=_clock
	elif motion.y>2. or absf(motion.x)>_flick_span*.4: _upstroke_at=-1.
	_last_touch=point

func end_pointer(id:int,point:Vector2,cancelled:=false)->void:
	if id!=_gesture.pointer_id:return
	var flick:=not cancelled and state==&"surf" and _upstroke_at>=0. and _clock-_upstroke_at<=.20 and _clock-_upstroke_last<=.10 and _upstroke_start.y-point.y>=_flick_span
	super.end_pointer(id,point,cancelled)
	if flick:ollie(clampf((_upstroke_start.y-point.y)/(_flick_span*1.6),.55,1.))
	_upstroke_at=-1.

func set_wave_field(field) -> void:
	super.set_wave_field(field)
	_packed_field = field != null and field.has_method("sample_surface")
	_has_pocket = field != null and field.has_method("tube_amount")
	_has_line=field!=null and field.has_method("ride_line")

func place_on_board(point:Vector3,direction:Vector3,speed:float,t:float,recovering:=false) -> void:
	if not recovering: cancel_input()
	heading=_flat(direction).normalized()
	if heading.is_zero_approx(): heading=Vector3.RIGHT
	velocity=heading*speed
	position=point
	position.y=_field.sample_height(point.x,point.z,t)+FOOT
	surface_normal=_field.sample_normal(point.x,point.z,t)
	_on_face=0.;_crush=0.;_yaw_speed=0.;lean=0.
	_rail_axis=heading;_climb_peak=0.;_ride_for=0.
	_state(&"surf")
	_orient(1.)

func _step(dt:float,t:float)->void:
	_clock+=dt;_cut_for=maxf(0.,_cut_for-dt)
	_read_keys(dt)
	_gesture.advance(dt,state==&"surf")
	charge=_gesture.charge
	var stick:=_stick()
	var intent:=_to_world(stick)
	var planar:=_flat(velocity)
	var flight:=state==&"air"
	if state!=&"surf": _climb_peak=0.
	if state==&"walk":
		velocity=planar.move_toward(intent*6.2,15.*dt)
		_turn(intent,4.2,12.,dt)
		position+=velocity*dt
		position.y=_ground_y(position.x,position.z)
		surface_normal=Vector3.UP
		if float(_field.sample_height(position.x,position.z,t))-position.y>.48:
			_state(&"swim")
		_orient(dt);return
	var sample_at:=position+planar*dt
	var at:=sample_at
	var sample: Dictionary = _field.sample_surface(at.x,at.z,t) if _packed_field else {}
	var h:float=sample.h if _packed_field else _field.sample_height(at.x,at.z,t)
	var n:Vector3=sample.n if _packed_field else _field.sample_normal(at.x,at.z,t)
	var flow:Vector3=sample.v if _packed_field else _field.sample_velocity(at.x,at.z,t)
	var ground:=_ground_y(at.x,at.z)
	if ground>=h-.27 and not flight:
		_state(&"walk");position.y=ground;velocity=planar;return
	surface_normal=surface_normal.lerp(n,1.-exp(-12.*dt)).normalized()
	wave_energy=smoothstep(.04,.48,_flat(n).length())
	landing_compression=move_toward(landing_compression,0.,dt*2.8)
	if state==&"swim" or state==&"wipeout":
		var fall:=state==&"wipeout"
		if fall: wipeout_progress=minf(1.,wipeout_progress+dt/0.85)
		paddling=not fall and stick.length()>.12
		var aim:=_face_bearing(intent,stick,t,planar.length())*6.2 if paddling else Vector3.ZERO
		_turn(aim.normalized(),4.4,11.,dt)
		planar=planar.move_toward(aim+_flat(flow)*.30,dt*(6.4 if paddling else 2.4))
		_on_face=_on_face+dt if paddling and planar.length()>3. else 0.
		if (fall and wipeout_progress>=1.) or (_on_face>.55 and h-ground>.9):
			_state(&"surf");
			if _rail_axis.is_zero_approx():_rail_axis=heading
			_crush=0.;_on_face=0.;wipeout_progress=0.
	else:
		# Commit to a shoulder, not perpetual yaw: holding a diagonal keeps its line.
		# A new grip selects a new reference; the moving camera never steers.
		if _rail_axis.is_zero_approx(): _rail_axis=heading
		# Point the rail; pulling behind the thumb anchor can cut back shoreward.
		var bearing:=atan2(stick.x*1.45,-stick.y*.48)
		var steer_target:=_rail_axis.rotated(Vector3.UP,-bearing) if stick.length_squared()>.015 else Vector3.ZERO
		if not flight and absf(stick.x)>.32:
			if _rail_sign*stick.x<-.32:
				_cut_for=.70
			_rail_sign=signf(stick.x)
		if _cut_for>0. and not flight:
			# Cut back around the nose (or tail for a backward stroke);
			# do not let the wave assistant send an outward drag into the beach.
			if heading.dot(steer_target)<-.45:
				steer_target=_rail_axis if stick.y<0. else -_rail_axis
			_turn(steer_target,4.0,19.,dt)
		else:
			if not flight:steer_target=_face_bearing(steer_target,stick,t,planar.length())
			_turn(steer_target,2.1 if not flight else .75,10.,dt)
		lean=clampf(lean,-1.,1.)
		var speed:=planar.length()
		if not flight:
			# Gravity contributes only along the rail. Carving redirects existing
			# momentum; in quiet water a deliberate stroke is needed to gain speed.
			var tangent:=heading.slide(n).normalized()
			speed+=(-9.81*tangent.y - .008*speed*speed) * dt
			# An active loaded turn can be pumped on exit. Limit the energy to
			# extending the rider's legs by 0.48 m; holding straight earns none.
			var load:=smoothstep(.42,1.35,absf(_yaw_speed))*wave_energy
			if speed>2.8 and load>.18:
				_pump_load=minf(1.,_pump_load+2.6*dt*load)
			elif _pump_load>0.:
				var release:=minf(_pump_load,1.8*dt)
				speed=sqrt(speed*speed+2.*9.81*.48*release)
				_pump_load-=release
			var stroke:=maxf(0.,-stick.y)
			speed+=stroke*maxf(0.,1.-speed/8.2)*5.3*dt
			planar=heading*clampf(speed,0.,21.)+_flat(flow).limit_length(2.5)*(.16*dt)
			_ride_for += dt
			var boost := _crest_boost(dt, planar, n)
			# The deliberate thumb flick wins if both takeoffs coincide.
			if _requested_jump > 0. and _jump_window > 0.:
				boost = lerpf(5.5, 9.3, _requested_jump)
			if boost > 0.:
				_state(&"air");_air_for=0.;_intentional_flight=true
				# Pop relative to the moving face. A rising wave must not swallow a
				# jump, and a falling one must not fling the rider like a launch pad.
				var wave_rate:=flow.y-n.dot(planar-_flat(flow))/maxf(.25,n.y)
				# A breaking face can pass the hull faster than the rail can carry it.
				# Keep normal takeoffs intact; steep faces still lift a rider without
				# donating the entire passing wave speed as a 20-metre catapult.
				var lift:=wave_rate if wave_rate<=3. else 3.+4.*tanh((wave_rate-3.)/4.)
				velocity.y=lift+boost
				_requested_jump=0.;flight=true
		else:
			_air_for+=dt;planar=planar.lerp(heading*speed,1.-exp(-.65*dt))
	_jump_window=maxf(0.,_jump_window-dt)
	at=position+planar*dt
	# Correct the predicted sample using its tangent plane, not another field scan.
	h-=n.dot(at-sample_at)/maxf(.25,n.y)
	var prev_y:=position.y
	position.x=at.x;position.z=at.z
	if flight:
		velocity.y-=12.1*dt
		position.y+=velocity.y*dt
		var surface_rate:=flow.y-n.dot(planar-_flat(flow))/maxf(.25,n.y)
		var floor_y:=maxf(ground,h+FOOT)
		if position.y<=floor_y and velocity.y<surface_rate:
			var impact:=maxf(0.,surface_rate-velocity.y)*maxf(.25,n.y)
			position.y=floor_y
			landing_compression=clampf(impact/9.,0.,1.)
			if h>ground+.27:
				water_entry.emit(position,Vector3(planar.x,velocity.y,planar.z)-flow,impact,_air_for)
			landed.emit(impact,true)
			_state(&"surf" if h>ground+.27 else &"walk")
			velocity.y=surface_rate
	else:
		# Deck suspension is relative to the moving face; not a lagging world-Y spring.
		var deck:=h+FOOT-.085*landing_compression
		var rate:=flow.y-n.dot(planar-_flat(flow))/maxf(.25,n.y)
		var residual:=prev_y+rate*dt-deck
		position.y=deck+clampf(residual*exp(-19.*dt),-.085,.09)
		velocity.y=(position.y-prev_y)/dt
	velocity.x=planar.x;velocity.z=planar.z
	deck_submergence=maxf(0.,h-position.y)
	physical_wetted_fraction=1. if state==&"surf" else 0.
	physical_planing=smoothstep(2.,6.,planar.length())*physical_wetted_fraction
	if state==&"surf":
		_slow_for=_slow_for+dt if planar.length()<1.25 else 0.
		if _slow_for>.65:
			_on_face=0.;_state(&"swim")
	if state==&"surf" or state==&"air":
		if t>=_probe_at:
			_probe_at=t+1./12.
			var ahead:=position+velocity*.16+surface_normal*1.12
			_lip_warning=_field.shell_contact(ahead,t+.16,.32)
			_pocket=float(_field.tube_amount(position+Vector3.UP*.8,t)) if _has_pocket else 0.
		var chest:=position+surface_normal*(.82-.23*lip_crouch)
		var hit:bool=_field.shell_contact(chest,t,.20)
		tube_amount=lerpf(tube_amount,_pocket,1.-exp(-10.*dt))
		lip_crouch=move_toward(lip_crouch,1. if _lip_warning or hit else _pocket*.70,dt*(12. if _lip_warning or hit else 3.))
		if hit:
			# Brief spray compresses the stance and drags the body with the jet;
			# persistent capture below separately loses the board.
			landing_compression=maxf(landing_compression,.68)
			var slip:=_flat(velocity-flow)*(1.-exp(-.90*dt))
			velocity-=slip
		# Brushing a rail or shoulder against spray is not being engulfed.
		# Lose the board only if the sheet captures the whole compressed trunk.
		var caught:=false
		if hit:
			caught=_field.shell_contact(position+surface_normal*.40,t,.095) and _field.shell_contact(position+surface_normal*.94,t,.095)
		_crush=move_toward(_crush,.25 if caught else 0.,dt*(1. if caught else 2.))
		if _crush>=.19:
			_state(&"wipeout");wipeout_progress=0.;velocity*=.55
	else:
		lip_crouch=move_toward(lip_crouch,0.,dt*3.);tube_amount=move_toward(tube_amount,0.,dt*3.);_pocket=0.;_lip_warning=false
	_orient(dt)

func _face_bearing(steer_target:Vector3,stick:Vector2,t:float,speed:float)->Vector3:
	if _has_line and absf(stick.x)>.28:
		if t-_line_at>=1./12.:
			_line=_field.ride_line(position.x,position.z,t)
			_line_at=t
		if is_finite(_line.x):
			# Aim across a moving contour using momentum we already have.
			# The rail turns normally; no force or position is injected.
			var along:=Vector3(1.,0.,_line.y).normalized()
			var across:=Vector3(-along.z,0.,along.x)
			# High trim takes the pocket. Pointing below the screen horizon
			# selects the low face; almost vertical input crosses the crest freely.
			var trim:=3.2*smoothstep(-.30,.65,stick.y)
			var error:=_line.x+trim+_line.z*(t-_line_at)-position.z
			var share:=clampf((_line.z+error*1.65)*across.z/maxf(3.,speed),-.76,.90)
			var rail_aim:=along*signf(steer_target.x)*sqrt(1.-share*share)+across*share
			var assist:=smoothstep(.22,.62,absf(stick.x))*(1.-smoothstep(6.,9.,absf(error)))
			assist*=1.-smoothstep(1.30,2.40,absf(stick.y)/absf(stick.x))
			# Guidance can trim a compatible line, not reverse a deliberate
			# escape to the beach or out to sea.
			assist *= smoothstep(-.25, .45, steer_target.normalized().dot(rail_aim))
			steer_target=steer_target.slerp(rail_aim,assist)
	return steer_target
