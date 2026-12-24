extends "res://rider/surf_controller.gd"
## The same field that draws the open face supports the board.
## A falling lip can hit the rider, never lift the deck like a second floor.
var _on_face := 0.0
var _crush := 0.0
var _packed_field := false
var _rail_axis := Vector3.ZERO
var lip_crouch := 0.0
var rail_compression:float:
	get: return _pump_load*.55
var _lip_warning := false
var _pocket := 0.0
# Last physical roof probe, independent of the smoothed camera effect.
var under_lip: bool:
	get: return state == &"surf" and _pocket > .12
var _probe_at := 0.0
var _has_pocket := false
var _has_line:=false
var _line_at:=-1.
var _line:=Vector3(INF,0.,0.)
var _rail_sign:=0.
var _cut_for:=0.
var _clock:=0.
var _grip_time:=0.
var _started_riding := false
var _last_touch:=Vector2.ZERO
var _upstroke_start:=Vector2.ZERO
var _upstroke_at:=-1.
var _upstroke_last:=-1.
var _flick_span:=35.

# One charge owner at a time. Joypad IDs are nonnegative.
const NO_CHARGE := -2
const KEYBOARD := -1
const FULL_POP_TIME := .55
var _pop_owner := NO_CHARGE
var _pop_charge := 0.0
var _shift := false
var _trigger := 0.0
var _gamepad := -1
var _analog := Vector2.ZERO
var _last_axis_at := -1.
var _brake := 0.0
var _guide_for := 0.0
var _entry_assist := false
var assisted: bool:
	get: return _entry_assist and state == &"surf"
var _caught_wave := false
var _side := 1.
var _coast_time := 0.
var _release_time := 0.
var _recovery := 0.
var _last_launch := -10.
var _previous_rise := 0.
var _ascent := 0.
var _impact_speed := 0.

# Forward from the beach works like a diagonal paddle. Retain the selected
# shoulder until a new stroke, an active cutback or a return towards shore.
func _assisted_axis(raw: Vector2, dt: float) -> Vector2:
	if not _packed_field or not easy_handling: return raw
	if state == &"swim" and raw.y < -.35 and _gesture_forward.z < -.45:
		_entry_assist = absf(raw.x)<.45
		if absf(raw.x)>.12: _side = signf(raw.x)
	if state == &"air" or state == &"walk": return raw
	if state == &"surf" and _entry_assist and raw.length()>.35 and absf(raw.x)>.45:
		_rail_axis = Vector3.FORWARD
	if absf(raw.x)>.45 or raw.y>.15:
		_entry_assist=false
	if raw.length()<.1 and _coast_time<=0.: _entry_assist=false
	if raw.length()>.3:
		_coast_time=1.5
	else:
		_coast_time=maxf(0.,_coast_time-dt)
	if _entry_assist and (raw.y<-.2 or _coast_time>0.):
		# Small corrections vary height on the face without dropping the rail.
		var trim:=clampf(raw.x*_side,-.44,.44)
		return Vector2(_side*.655,-.756+trim*1.65)
	return raw

var air_rotation := 0.
var _spin_speed := 0.
var _flight_axis := Vector3.FORWARD

# Angular impulse is separate from the ballistic trajectory. A full turn
# locks the nose along the launch direction. A late start risks a skid.
func _spin(dt: float, stick: Vector2) -> void:
	var push := smoothstep(.34,.88,absf(stick.x))
	_spin_speed = move_toward(_spin_speed, -signf(stick.x)*push*7.9, dt*30.)
	air_rotation = clampf(air_rotation + _spin_speed*dt,-TAU,TAU)
	if absf(air_rotation) > TAU-.001: _spin_speed = 0.
	heading = _flight_axis.rotated(Vector3.UP,air_rotation)
	lean = lerpf(lean, _spin_speed/9., 1.-exp(-9.*dt))
	_yaw_speed = 0.


# The last strong ascent, measured along the rail. Reuse the contact normal;
# no extra wave/physics queries are needed for an automatic crest launch.
var _climb_peak := 0.0
var _climb_normal := Vector3.UP

func _steer_only_gesture() -> bool: return false

func _ready() -> void:
	Input.joy_connection_changed.connect(_controller_changed)

func _controller_changed(device: int, connected: bool) -> void:
	if connected: return
	if device == _gamepad:
		_analog = Vector2.ZERO
		_trigger = 0.0
		_gamepad = -1
	if device == _pop_owner: _cancel_pop()

func _cancel_pop() -> void:
	_pop_owner = NO_CHARGE
	_pop_charge = 0.0

func cancel_input() -> void:
	super.cancel_input()
	_entry_assist=false
	_coast_time=0.
	_cancel_pop()
	_key_axis = Vector2.ZERO
	_analog = Vector2.ZERO
	_last_axis_at = -1.
	_trigger = 0.0
	_shift = false
	_brake = 0.0
	_upstroke_at = -1.0
	_rail_sign = 0.0
	_cut_for = 0.0
	_guide_for = 0.0

func _input(event: InputEvent) -> void:
	super._input(event)
	if not _enabled or event.is_echo(): return
	if event is InputEventJoypadMotion:
		if event.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_TRIGGER_LEFT]:
			return
		if _gamepad != event.device:
			_analog = Vector2.ZERO
			_trigger = 0.0
			_gamepad = event.device
		match event.axis:
			JOY_AXIS_LEFT_X: _analog.x = event.axis_value
			JOY_AXIS_LEFT_Y: _analog.y = event.axis_value
			JOY_AXIS_TRIGGER_LEFT: _trigger = smoothstep(.05, 1., event.axis_value)
		return
	if event is InputEventKey and event.keycode == KEY_SHIFT:
		_shift = event.pressed and not event.is_canceled()
		return
	var source := NO_CHARGE
	if event is InputEventKey and event.keycode == KEY_SPACE:
		source = KEYBOARD
	elif event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
		source = event.device
	if source == NO_CHARGE or state != &"surf": return
	if event.is_pressed() and _pop_owner == NO_CHARGE:
		_pop_owner = source
		_guide_for = 0.
	elif not event.is_pressed() and source == _pop_owner:
		if not event.is_canceled(): ollie(lerpf(.36, 1., _pop_charge))
		_cancel_pop()
	if is_inside_tree(): get_viewport().set_input_as_handled()

func _read_keys(dt: float) -> void:
	var compass := _gesture_forward
	super._read_keys(dt)
	# The built-in UI directions use a large menu dead zone. Retain the
	# full thumbstick travel for small corrections, including diagonals.
	var reach := _analog.length()
	if reach > .16:
		var pressure := clampf((reach - .16) / .84, 0., 1.)
		if pressure > _key_axis.length(): _key_axis = _analog * (pressure / reach)
	if _gesture.active():
		_last_axis_at = -1.
		return
	# Cross the controller dead zone or change keys without accidentally
	# committing to a new compass halfway through a cutback.
	var same_stroke := _clock - _last_axis_at < .13
	if same_stroke: _gesture_forward = compass
	if _key_axis.is_zero_approx(): return
	if not same_stroke:
		# A fresh stroke starts from the new view (walking/paddling) or rail (surf).
		_rail_axis = heading
		_rail_sign = 0.
	_last_axis_at = _clock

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
	if velocity.y < -.8 or under_lip: return 0.
	if _brake > .1 or _pop_owner != NO_CHARGE: return 0.
	if _ride_for < .15 or planar.length_squared() < 15.: return 0.
	var carried := minf(prior_climb, _climb_peak)
	if carried < 1.8 or climb > minf(1.75, carried * .52): return 0.
	return clampf(3.2 + _climb_peak * .48, 4.8, 7.3)

func begin_pointer(id:int,point:Vector2,viewport_size:Vector2) -> bool:
	var began:=super.begin_pointer(id,point,viewport_size)
	if began:
		_entry_assist=false
		_guide_for=0.
		_rail_axis=heading
		_started_riding = state == &"surf"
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
	if state==&"surf" and (_started_riding or _clock-_grip_time>.24) and motion.y < -.8 and -motion.y > absf(motion.x)*.65:
		if _upstroke_at<0. or _clock-_upstroke_at>.18 or _clock-_upstroke_last>.085:
			_upstroke_at=_clock;_upstroke_start=_last_touch
		_upstroke_last=_clock
	elif motion.y>2. or absf(motion.x)>_flick_span*.4: _upstroke_at=-1.
	_last_touch=point

func end_pointer(id:int,point:Vector2,cancelled:=false)->void:
	if id!=_gesture.pointer_id:return
	var flick:=not cancelled and state==&"surf" and _upstroke_at>=0. and _clock-_upstroke_at<=.20 and _clock-_upstroke_last<=.10 and _upstroke_start.y-point.y>=_flick_span
	# A stationary press is a tail brake. Only launch a charged jump
	# when the thumb leaves the centre, even on a jittery touch screen.
	if not cancelled and state == &"surf" and _gesture.may_pump() and point.distance_to(_gesture.origin) < _flick_span * .55:
		_gesture.cancel()
		charge = _pop_charge
		_upstroke_at = -1.
		return
	super.end_pointer(id,point,cancelled)
	if flick:ollie(clampf((_upstroke_start.y-point.y)/(_flick_span*1.6),.55,1.))
	_upstroke_at=-1.

func set_wave_field(field) -> void:
	super.set_wave_field(field)
	_packed_field = field != null and field.has_method("sample_surface")
	_has_pocket = field != null and field.has_method("tube_amount")
	_has_line=field!=null and field.has_method("ride_line")

func _state(next: StringName) -> void:
	if next == state: return
	if next != &"surf":
		_cancel_pop()
		_guide_for = 0.
	if next == &"walk":
		# A wave can carry the rider straight onto sand, skipping the swim
		# branch which normally fades out the pocket and compressed pose.
		_on_face = 0.
		_pocket = 0.
		_lip_warning = false
		tube_amount = 0.
		lip_crouch = 0.
		wave_energy = 0.
		wipeout_progress = 0.
		surface_normal = Vector3.UP
		_requested_jump = 0.
	super._state(next)

func _planing_scale() -> float:
	# Higher-volume boards can pop up and keep planing at lower speed.
	return 1. + _profile.w - BOARDS[&"shortboard"].w

func place_on_board(point:Vector3,direction:Vector3,speed:float,t:float,recovering:=false) -> void:
	if _field == null: return
	if not recovering: cancel_input()
	heading=_flat(direction).normalized()
	if heading.is_zero_approx(): heading=Vector3.RIGHT
	velocity=heading*clampf(speed,0.,21.)
	position=point
	position.y=_field.sample_height(point.x,point.z,t)+FOOT
	surface_normal=_field.sample_normal(point.x,point.z,t)
	_on_face=0.;_crush=0.;_yaw_speed=0.;lean=0.
	_rail_axis=heading;_climb_peak=0.;_ride_for=0.
	# A practice restart can rewind the clock, switch shoulders, or both.
	_probe_at=t;_line_at=t-1.;_pocket=0.;_lip_warning=false
	wipeout_progress=0.;landing_compression=0.;_air_for=0.
	lip_crouch=0.;tube_amount=0.;_pump_load=0.;_slow_for=0.
	deck_submergence=0.;_guide_for=0.
	last_landing={};last_takeoff={}
	_caught_wave=false;_last_launch=-10.;_previous_rise=0.;_ascent=0.;_release_time=0.;_recovery=0.
	air_rotation=0.;_spin_speed=0.
	_state(&"surf")
	physical_wetted_fraction=1.
	physical_planing=smoothstep(2.,6.,velocity.length()/_planing_scale())
	_orient(1.)

## Optional one-second trim for a practice start. It uses the same rail and
## turn limits as a diagonal gesture, and drops out on the first input.
func start_ride(point: Vector3, direction: Vector3, speed: float, t: float, guide := false) -> void:
	place_on_board(point, direction, speed, t)
	if state == &"surf" and _has_pocket:
		_pocket = _field.tube_amount(position + Vector3.UP*.8, t)
		tube_amount = _pocket
	if guide and _has_line and state == &"surf": _guide_for = 1.

func _rail_motion(previous: Vector3, speed: float, dt: float) -> Vector3:
	# A hard turn points the nose faster than the fins can redirect momentum.
	# Keep some sideways motion and dissipate energy as the rail bites.
	var load := smoothstep(1.7, 3.8, absf(_yaw_speed)) * smoothstep(5., 12., speed)
	if load <= .001 or previous.is_zero_approx(): return heading * speed
	var offset := heading.signed_angle_to(previous.normalized(), Vector3.UP)
	var grip := _profile.y * lerpf(18., 3., load)
	var slip := clampf(offset, -.55, .55) * exp(-grip * dt)
	return heading.rotated(Vector3.UP, slip) * speed * exp(-absf(slip) * dt)

func _step(dt:float,t:float)->void:
	_clock+=dt;_cut_for=maxf(0.,_cut_for-dt)
	_read_keys(dt)
	_gesture.advance(dt,state==&"surf")
	if _pop_owner != NO_CHARGE:
		_pop_charge = minf(1., _pop_charge + dt / FULL_POP_TIME)
	charge=maxf(_gesture.charge, _pop_charge)
	var pressure := 1. if _shift else _trigger
	if _gesture.may_pump(): pressure = maxf(pressure, _gesture.charge)
	_brake = move_toward(_brake, pressure if state == &"surf" else 0., dt * 7.)
	var stick:=_assisted_axis(_stick(),dt)
	_release_time=maxf(0.,_release_time-dt)
	_recovery=maxf(0.,_recovery-dt)
	if not stick.is_zero_approx() or pressure > 0. or state != &"surf": _guide_for = 0.
	var intent:=_to_world(stick)
	var planar:=_flat(velocity)
	var flight:=state==&"air"
	landing_compression=move_toward(landing_compression,0.,dt*2.8)
	if state!=&"surf":
		_climb_peak=0.;_ascent=0.;_previous_rise=0.
	if state==&"walk":
		velocity=planar.move_toward(intent*6.2,15.*dt)
		_turn(intent,4.2,12.,dt)
		position+=velocity*dt
		position.y=_ground_y(position.x,position.z)
		surface_normal=Vector3.UP
		if float(_field.sample_height(position.x,position.z,t))-position.y>.48:
			_state(&"swim")
			_caught_wave=false
		_orient(dt);return
	var sample_at:=position+planar*dt
	var at:=sample_at
	var sample: Dictionary = _field.sample_surface(at.x,at.z,t) if _packed_field else {}
	var h:float=sample.h if _packed_field else _field.sample_height(at.x,at.z,t)
	var n:Vector3=sample.n if _packed_field else _field.sample_normal(at.x,at.z,t)
	var flow:Vector3=sample.v if _packed_field else _field.sample_velocity(at.x,at.z,t)
	var ground:=_ground_y(at.x,at.z)
	if ground>=h-.27 and not flight:
		position=Vector3(at.x,ground,at.z)
		velocity=planar
		_state(&"walk")
		_orient(dt)
		return
	surface_normal=surface_normal.lerp(n,1.-exp(-12.*dt)).normalized()
	wave_energy=smoothstep(.04,.48,_flat(n).length())
	var planing_scale := _planing_scale()
	if state==&"swim" or state==&"wipeout":
		var fall:=state==&"wipeout"
		if fall:
			var before:=wipeout_progress
			wipeout_progress=minf(1.,wipeout_progress+dt/.92)
			if before<.52 and wipeout_progress>=.52:
				water_entry.emit(position,velocity,10.,0.)
		paddling=not fall and stick.length()>.12
		if fall:
			# The breaker throws the rider inshore, then the board pulls back.
			var wash:=Vector3(velocity.x*.34,0.,6.5+.25*_impact_speed)
			planar=planar.lerp(wash,1.-exp(-5.*dt))
		var aim:=_face_bearing(intent,stick,t,planar.length())*6.2 if paddling else Vector3.ZERO
		_turn(aim.normalized(),4.4,11.,dt)
		planar=planar.move_toward(aim+_flat(flow)*.30,dt*(6.4 if paddling else 2.4))
		_on_face=_on_face+dt if paddling and planar.length()>3.*planing_scale else 0.
		var remount := fall and wipeout_progress >= 1.
		if remount or (_on_face>.55 and h-ground>.9):
			_state(&"surf");
			if remount:
				_recovery=1.2;_release_time=3.2
				# Recover in the local flow. An old turn or warning from the
				# swallowed rail must not carry over onto the new face.
				_yaw_speed=0.;_cut_for=0.;_rail_sign=0.;_probe_at=t;_line_at=t-1.
				if not _gesture.active() and stick.is_zero_approx() and planar.length_squared() > .25:
					heading = planar.normalized()
			if _rail_axis.is_zero_approx() or (remount and stick.is_zero_approx()): _rail_axis=heading
			_crush=0.;_on_face=0.;wipeout_progress=0.
	else:
		# Commit to a shoulder, not perpetual yaw: holding a diagonal keeps its line.
		# A new grip selects a new reference; the moving camera never steers.
		if _rail_axis.is_zero_approx(): _rail_axis=heading
		# Point the rail; pulling behind the thumb anchor can cut back shoreward.
		var bearing:=atan2(stick.x*1.45,-stick.y*.48)
		# A small lateral input should not command an immediate 90° turn.
		bearing *= smoothstep(.08, .83, stick.length())
		var steer_target:=_rail_axis.rotated(Vector3.UP,-bearing) if stick.length_squared()>.01 else Vector3.ZERO
		if _entry_assist and not under_lip and (position.z < -22. or _caught_wave) and not flight:
			# Follow the reef between peaks instead of running off into deep water.
			var correction:=clampf((-25.-position.z)*.14,-1.15,.72)
			steer_target=Vector3(_side,0.,correction).normalized()
		if _guide_for > 0.:
			_guide_for = maxf(0., _guide_for - dt)
			steer_target = _face_bearing(heading, Vector2(.7 * signf(_rail_axis.x), -.7), t, planar.length())
		var turn_scale: float = _profile.x / BOARDS[&"shortboard"].x
		turn_scale *= lerpf(1., .72, _brake)
		if not flight and absf(stick.x)>.32:
			if _rail_sign*stick.x<-.32:
				_cut_for=.70
			_rail_sign=signf(stick.x)
		if flight:
			_spin(dt,_stick())
		elif _cut_for>0.:
			# Cut back around the nose (or tail for a backward stroke);
			# do not let the wave assistant send an outward drag into the beach.
			if heading.dot(steer_target)<-.45:
				steer_target=_rail_axis if stick.y<0. else -_rail_axis
			_turn(steer_target,4.65*turn_scale,23.,dt)
		else:
			steer_target=_face_bearing(steer_target,stick,t,planar.length())
			_turn(steer_target,2.1*turn_scale,10.,dt)
		lean=clampf(lean,-1.,1.)
		var speed:=planar.length()
		if not flight:
			# Gravity contributes only along the rail. Carving redirects existing
			# momentum; in quiet water a deliberate stroke is needed to gain speed.
			var tangent:=heading.slide(n).normalized()
			speed=maxf(0.,speed+(-9.81*tangent.y - .008*_profile.z*speed*speed)*dt)
			# Drag the tail to stay behind the falling curtain. The brake
			# cannot push a stalled rider forward or yank them to a stop.
			speed -= maxf(0., speed - 2.) * (1. - exp(-.85 * _brake * dt))
			# An active loaded turn can be pumped on exit. Limit the energy to
			# extending the rider's legs by 0.48 m; holding straight earns none.
			var load:=smoothstep(.42,1.35,absf(_yaw_speed))*wave_energy
			if speed>2.8 and load>.18:
				_pump_load=minf(1.,_pump_load+2.6*dt*load)
			elif _pump_load>0.:
				var release:=minf(_pump_load,1.8*dt)
				speed=sqrt(speed*speed+2.*9.81*.48*release)
				_pump_load-=release
			var stroke:=maxf(0.,-stick.y) * (1. - _brake)
			var guided:=false
			if _packed_field:
				# Carry speed between peaks. A stroke out to sea drives up the
				# next face. A brake always overrides propulsion.
				guided = under_lip or (_line.x < INF and absf(_line.x-position.z)<5. and t-_line_at<.15)
				if under_lip: _caught_wave=true
				if guided: _release_time=3.2
				var drive:=maxf(stroke,absf(stick.x)*.84*(1.-_brake))
				var cruise:=11.8 if guided else 16.8
				if _release_time>0. and not guided:
					drive=maxf(drive,.68*(1.-_brake))
				if not _caught_wave and absf(stick.x)>.38 and _ride_for<2.6:
					speed+=stroke*maxf(0.,1.-speed/8.2)*5.3*dt
				else:
					speed+=drive*clampf((cruise-speed)*1.65,0.,12.)*dt
			else:
				speed+=stroke*maxf(0.,1.-speed/8.2)*5.3*dt
			planar=_rail_motion(planar,clampf(speed,0.,21.),dt)+_flat(flow).limit_length(2.5)*(.16*dt)
			_ride_for += dt
			var boost := _crest_boost(dt, planar, n)
			# The surface itself rises under the board. Remember real ascent,
			# launch when its upward speed begins to roll over at the crest.
			var rise := (h + FOOT - position.y)/dt
			if rise > .25: _ascent += minf(24.,rise)*dt
			elif rise < -1.: _ascent = 0.
			var open := not under_lip and _brake < .1 and _pop_owner == NO_CHARGE
			var lip_exit := _entry_assist and _caught_wave and _release_time>2.95 and _pocket<.06 and h>4. and speed>8. and _ride_for>3.
			if _packed_field:
				# Keep the board in contact until the ramp rises more slowly than
				# the takeoff. Launching earlier would land again in the same tick.
				if _ascent>1. and _previous_rise>2. and rise<5. and rise<_previous_rise*.72 and speed>4.:
					boost=maxf(boost,clampf(4.4+.22*speed,5.4,8.2))
				if h<.65 or rise>5. or (guided and not _caught_wave) or (_ride_for<2. and absf(stick.x)>.45):
					boost=0.
				if lip_exit and rise<4. and rise>-.9:
					boost=7.6
				if stick.is_zero_approx() and not last_takeoff.is_empty(): boost=0.
			_previous_rise=maxf(rise,_previous_rise-14.*dt)
			if not open or _clock-_last_launch < 1.1 or _recovery>0. or _cut_for>0.: boost=0.
			# The deliberate thumb flick wins if both takeoffs coincide.
			if _requested_jump > 0. and _jump_window > 0.:
				boost = lerpf(5.5, 9.3, _requested_jump)
			if boost > 0.:
				_state(&"air");_air_for=0.;_intentional_flight=true
				_flight_axis = planar.normalized() if speed > .1 else heading
				air_rotation = 0.
				_spin_speed = 0.
				# Pop relative to the moving face. A rising wave must not swallow a
				# jump, and a falling one must not fling the rider like a launch pad.
				var wave_rate:=flow.y-n.dot(planar-_flat(flow))/maxf(.25,n.y)
				# A breaking face can pass the hull faster than the rail can carry it.
				# Keep normal takeoffs intact; steep faces still lift a rider without
				# donating the entire passing wave speed as a 20-metre catapult.
				var lift:=wave_rate if wave_rate<=3. else 3.+4.*tanh((wave_rate-3.)/4.)
				velocity.y=lift+boost if _requested_jump>0. else clampf(lift+boost,5.3,8.75)
				_last_launch=_clock
				last_takeoff={"time":t,"position":position,"speed":planar.length(),"vertical":velocity.y,"manual":_requested_jump>0.}
				_requested_jump=0.;flight=true
		else:
			_air_for+=dt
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
		var wet_landing := h > ground + .27
		if not wet_landing: surface_rate = 0.
		var floor_y:=h+FOOT if wet_landing else ground
		if position.y<=floor_y and velocity.y<surface_rate:
			var impact:=maxf(0.,surface_rate-velocity.y)*maxf(.25,n.y)
			position.y=floor_y
			landing_compression=clampf(impact/9.,0.,1.)
			if wet_landing:
				water_entry.emit(position,Vector3(planar.x,velocity.y,planar.z)-flow,impact,_air_for)
			# Landing across the fins costs speed. A clean landing lets the
			# next turn start immediately, even when the wave itself is rising.
			var alignment := heading.dot(planar.normalized())
			var skid := 1. - smoothstep(.50, .98, alignment)
			var slam := smoothstep(10., 19., impact)
			var loss := .34 * skid + .18 * slam
			planar *= 1. - loss
			var clean := loss < .12
			var full_turn := absf(air_rotation) > deg_to_rad(343.) and clean and wet_landing
			if full_turn and planar.length() > 2.:
				planar = (planar * 1.15).limit_length(21.)
			last_landing={"spin":full_turn,"time":t,"position":position,"clean":clean,"impact":impact,"alignment":alignment,
					"quality":1.-loss,"reason":"landing" if wet_landing else "sand"}
			landed.emit(impact, clean)
			_state(&"surf" if wet_landing else &"walk")
			velocity.y=surface_rate
	else:
		# Deck suspension is relative to the moving face; not a lagging world-Y spring.
		var deck:=h+FOOT-.085*landing_compression
		var rate:=flow.y-n.dot(planar-_flat(flow))/maxf(.25,n.y)
		if state==&"wipeout":
			deck += .72*sin(2.*PI*wipeout_progress)*sin(PI*wipeout_progress)
		var residual:=prev_y+rate*dt-deck
		position.y=deck+clampf(residual*exp(-19.*dt),-.085,.09)
		velocity.y=(position.y-prev_y)/dt
	velocity.x=planar.x;velocity.z=planar.z
	deck_submergence=maxf(0.,h-position.y)
	physical_wetted_fraction=1. if state==&"surf" else 0.
	physical_planing=smoothstep(2.,6.,planar.length()/planing_scale)*physical_wetted_fraction
	if state==&"surf":
		_slow_for=_slow_for+dt if planar.length()<1.25*planing_scale else 0.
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
		lip_crouch=move_toward(lip_crouch,1. if _lip_warning or hit else maxf(_brake, _pocket*.70),dt*(12. if _lip_warning or hit else 5.))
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
		# A slow rider gets buried. Crossing the curtain at speed throws
		# the rider off the deck unless crouched or trimming along the face.
		var stalled := _lip_warning and _crush>.055 and _flat(velocity).length()<7.
		var broadside := absf(velocity.z-flow.z)>6. and caught and not _entry_assist
		var slammed := hit and _brake<.15 and (stalled or broadside)
		if (_crush>=.15 or slammed) and _recovery<=0.:
			_impact_speed=velocity.length()
			water_entry.emit(position,velocity,clampf(_impact_speed+5.,8.,17.),0.)
			_entry_assist=false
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
			var trim:=4.3*smoothstep(-.30,.65,stick.y)
			var error:=_line.x+trim+_line.z*(t-_line_at)-position.z
			var share:=clampf((_line.z+error*1.65)*across.z/maxf(3.,speed),-.76,.90)
			var rail_aim:=along*(_side if _entry_assist else signf(steer_target.x))*sqrt(1.-share*share)+across*share
			var assist:=smoothstep(.22,.62,absf(stick.x))*(1.-smoothstep(6.,9.,absf(error)))
			assist*=1.-smoothstep(1.30,2.40,absf(stick.y)/absf(stick.x))
			# Guidance can trim a compatible line, not reverse a deliberate
			# escape to the beach or out to sea.
			assist *= smoothstep(-.25, .45, steer_target.normalized().dot(rail_aim))
			if _entry_assist and state==&"surf":
				assist=1.-smoothstep(4.5,9.,absf(error))
				if _caught_wave: assist*=1.-smoothstep(-18.,-11.,position.z)
			steer_target=steer_target.slerp(rail_aim,assist)
	return steer_target
