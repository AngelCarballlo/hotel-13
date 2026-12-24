extends "res://presentation/chase_camera.gd"
## Default sandbox chase. The open-water boom orbits the rider on every heading;
## only a real barrel can temporarily pick a side shot to see under the lip.
const NO_TOUCH := -1
const LAND_REAR := 7.0
const WET_REAR := 8.6
const LAND_HEIGHT := 2.95
const WET_HEIGHT := 2.15
const STICK_DEADZONE := .20
const BOOM_LENGTHS := [8.8,7.0,5.6,4.4]
const FACE_OFFSETS := [1.4,.2,2.5,-1.0,3.4]
var _steer_touch := NO_TOUCH
var _look_touch := NO_TOUCH
var _look_mouse := false
var _manual_yaw := 0.0
var _manual_pitch := 0.0
var _pitch := 0.0
var _stick_id := -1
var _look_stick := Vector2.ZERO
var _look_hold := 0.0

var future_height: Callable
var _lift_next:=0.
var _rise:=0.
var _hold_open:=0.
var track_section:Callable
var _arm_time:=0.
var _phase_arm:=Vector3.ZERO
var _arm_reach:=8.5
var camera_solid: Callable
var pocket_line: Callable
var pocket_air: Callable
var _shot_side := 0.
var _shot_distance := 0.
var _scout_in := 0.
var _water_side:=0.
var _crest_clearance:=0.
var _crest_timer:=0.
var _pocket_offset := Vector3.ZERO
var _rail := 1.
var _inside := 0.
var _wet_mix := 0.
var _speed_lens := 0.
var _air_mix := 0.
var _turn_rate := 0.
var _last_track := Vector3.ZERO

func _ready() -> void:
	super._ready()
	if not Input.joy_connection_changed.is_connected(_joy_changed):
		Input.joy_connection_changed.connect(_joy_changed)

func _joy_changed(device: int, connected: bool) -> void:
	if not connected and device == _stick_id:
		_look_stick = Vector2.ZERO
		_stick_id = -1
		_look_hold = 0.

func steering_heading() -> Vector3:
	# A fresh stroke starts in the view the player sees. A rescue shot inside
	# a tube is visual only: crossing the curtain must not reverse the controls.
	return _bearing()

func _bearing() -> Vector3:
	return Vector3(-sin(_yaw),0.,-cos(_yaw))

func _open_offset() -> Vector3:
	# Pull out to read the landing. Tilt around the surfer's torso so looking
	# down changes the angle without pushing the board through the frame.
	var rear := lerpf(LAND_REAR+3., WET_REAR, _wet_mix) + .66*_speed_lens + 2.2*_air_mix
	var height := lerpf(LAND_HEIGHT, WET_HEIGHT, _wet_mix) + .38*_speed_lens + .54*_air_mix
	var boom := Vector2(rear, height - 1.0).rotated(_pitch) * _zoom
	# A wider beach view reveals the horizon but keeps a new forward
	# stroke aligned with the visible camera, not an imaginary compass.
	return -_bearing()*boom.x+Vector3.UP*(boom.y+1.+1.65*(1.-_wet_mix))

func _clear_look() -> void:
	_steer_touch = NO_TOUCH
	_look_touch = NO_TOUCH
	_look_mouse = false
	_look_stick = Vector2.ZERO
	_stick_id = -1
	_look_hold = 0.0

func _start_look() -> void:
	_manual_yaw = _yaw
	_manual_pitch = _pitch
	_look_hold = .9

func _orbit(drag: Vector2) -> void:
	_manual_yaw = wrapf(_manual_yaw - drag.x, -PI, PI)
	_manual_pitch = clampf(_manual_pitch + drag.y, -.19, .62)

func _stick_motion(event: InputEventJoypadMotion) -> void:
	if event.axis != JOY_AXIS_RIGHT_X and event.axis != JOY_AXIS_RIGHT_Y: return
	if event.device != _stick_id:
		if _look_stick.length() > STICK_DEADZONE: return
		_stick_id = event.device
		_look_stick = Vector2.ZERO
	var active := _look_stick.length() > STICK_DEADZONE
	if event.axis == JOY_AXIS_RIGHT_X: _look_stick.x = event.axis_value
	else: _look_stick.y = event.axis_value
	if not active and _look_stick.length() > STICK_DEADZONE:
		_start_look()

# Claim only a secondary gesture which starts outside the UI. Let the rider
# claim the first pointer as usual; release/motion are captured by their owner.
func _unhandled_input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION: return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_look_mouse = true
	elif event is InputEventScreenTouch and event.pressed and not event.is_canceled():
		if _steer_touch == NO_TOUCH:
			_steer_touch = event.index
			return
		if event.index == _steer_touch or _look_touch != NO_TOUCH: return
		_look_touch = event.index
	else: return
	_start_look()
	get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION: return
	if event is InputEventJoypadMotion:
		_stick_motion(event)
		return
	var drag := Vector2.ZERO
	if event is InputEventScreenTouch and not event.pressed:
		if event.index == _steer_touch:
			_steer_touch = NO_TOUCH
			return # the rider owns this release
		if event.index != _look_touch: return
		_look_touch = NO_TOUCH
	elif event is InputEventScreenDrag and event.index == _look_touch:
		drag = event.relative
	elif _look_mouse and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		_look_mouse = false
	elif _look_mouse and event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			drag = event.relative
		else:
			_look_mouse = false
	else: return
	var size := get_viewport().get_visible_rect().size
	_orbit(drag * Vector2(TAU, 1.8) / maxf(1., minf(size.x, size.y)))
	get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_clear_look()

func reset_chase(p: Vector3, heading:Vector3=Vector3.FORWARD,state:StringName=&"walk")->void:
	super.reset_chase(p,heading,state)
	_clear_look()
	_wet_mix = float(state != &"walk")
	_inside = 0.; _speed_lens = 0.; _rise = 0.; _hold_open = 0.
	_air_mix = 0.; _pitch = 0.; _turn_rate = 0.
	_last_track = Vector3.ZERO
	_crest_timer=0.;_crest_clearance=0.;_arm_time=0.
	_phase_arm=Vector3.ZERO;_arm_reach=8.5
	_rail = -1. if heading.x < 0. else 1.
	_pocket_offset = Vector3.ZERO
	_shot_side = 0.; _scout_in = 0.; _lift_next = 0.
	global_position = p + _open_offset()
	_focus = p+Vector3.UP*1.15
	# A practice start can already be under a complete roof. Choose a safe
	# shoulder before the first frame, while the rider's tube signal ramps up.
	if state == &"surf" and pocket_air.is_valid() and pocket_line.is_valid() and _height_sampler.is_valid():
		if float(pocket_air.call(p+Vector3.UP*.8)) > .2:
			var eye := _find_pocket_eye(p)
			if _shot_side != 0.:
				_inside = 1.
				_pocket_offset = eye-p
				global_position = eye
				_focus = p+Vector3.UP*.88
	_clear_lens()
	look_at(_focus); fov = lerpf(53.,57.,_wet_mix)+5.*_inside

# Predict a short arc from the actual travel direction. A hard reversal or
# an aerial spin should not swing the camera ahead of the board.
func _follow_heading(dt: float, heading: Vector3, travel: Vector3, speed: float,
		riding: bool, airborne: bool) -> bool:
	var turn := 0.
	if riding and not airborne and speed > 2. and _last_track.dot(travel) > .75:
		turn = clampf(_last_track.signed_angle_to(travel, Vector3.UP)/dt, -3., 3.)
	_last_track = travel if riding and not airborne else Vector3.ZERO
	_turn_rate = lerpf(_turn_rate, turn, 1.-exp(-10.*dt))
	var dir := _flat(heading)
	if riding and not travel.is_zero_approx():
		dir = travel if airborne or dir.is_zero_approx() else travel.lerp(dir,.35).normalized()
		dir = dir.rotated(Vector3.UP, .12*_turn_rate*(1.-_inside))
	elif not travel.is_zero_approx() and dir.dot(travel) > -.15:
		dir = dir.lerp(travel,smoothstep(1.,8.,speed)*.34).normalized()
	var stick := smoothstep(STICK_DEADZONE, 1., _look_stick.length())
	if stick > 0.:
		_orbit(_look_stick.normalized()*Vector2(3.35,1.35)*stick*dt)
	var looking := _look_mouse or _look_touch != NO_TOUCH or stick > 0.
	if not looking and speed > .8:
		_look_hold = maxf(0.,_look_hold-dt)
	var manual := looking or _look_hold > 0.
	_pitch = lerpf(_pitch, _manual_pitch if manual else 0., 1.-exp(-(10. if manual else 4.)*dt))
	if manual or not dir.is_zero_approx():
		var diff := angle_difference(_yaw, _manual_yaw if manual else atan2(-dir.x,-dir.z))
		var limit := (5.8 if looking else (3.4 if riding else 2.85))*dt
		_yaw += clampf(diff*(1.-exp(-(14. if looking else 6.)*dt)), -limit, limit)
	return manual

func _read_face(dt: float, p: Vector3, v: Vector3, state: StringName, manual: bool) -> void:
	_lift_next -= dt
	if state != &"surf" and state != &"air":
		_rise = 0.
	elif future_height.is_valid() and _lift_next <= 0.:
		_lift_next = .1
		var horizon := .40
		var dest := p + Vector3(v.x,0.,v.z)*horizon
		_rise = clampf(float(future_height.call(dest,horizon))-p.y,0.,5.)
	if _rise > 1.3 or v.y > 5.: _hold_open = .65
	else: _hold_open = maxf(0.,_hold_open-dt)
	var lock_tube := 0.
	if state == &"surf" and not manual and pocket_line.is_valid() and _height_sampler.is_valid():
		# A real roof takes priority over an open-water crest forecast.
		lock_tube = smoothstep(.04,.31,_tube)
	_inside = lerpf(_inside,lock_tube,1.-exp(-(8. if manual else 4.5)*dt))
	var nearing:=false
	if not track_section.is_valid() and state==&"surf" and not manual and pocket_line.is_valid():
		var entry:Vector3=pocket_line.call(p.x,p.z)
		nearing=is_finite(entry.x) and absf(p.z-entry.x)<6.
	if (_inside > .05 or nearing) and not track_section.is_valid():
		_scout_in -= dt
		if _scout_in <= 0. or _pocket_offset.is_zero_approx():
			_scout_in = .12
			_pocket_offset = _find_pocket_eye(p)-p
	else:
		_pocket_offset = Vector3.ZERO
		_shot_side = 0.

func _place_eye(dt: float, p: Vector3, carry: Vector3, manual: bool) -> void:
	var target := _open_offset()
	if _hold_open > 0.: target.y = maxf(target.y, 1.6+_rise*.88)
	var target_yaw := atan2(target.x,target.z)
	var target_radius := Vector2(target.x,target.z).length()
	# Interpolate azimuth and radius separately. Blending Cartesian offsets
	# between opposite shoulders can pull the lens through the surfer.
	if not _pocket_offset.is_zero_approx():
		var blend := maxf(.72,smoothstep(.04,.55,_inside))
		target_yaw = lerp_angle(target_yaw, atan2(_pocket_offset.x,_pocket_offset.z), blend)
		target_radius = lerpf(target_radius, Vector2(_pocket_offset.x,_pocket_offset.z).length(), blend)
		target.y = lerpf(target.y,_pocket_offset.y,blend)
	var old := global_position + carry - p
	var heading_eye := atan2(old.x,old.z)
	var change := angle_difference(heading_eye,target_yaw)
	var gain := 1.-exp(-(15. if manual else 8.)*dt)
	var max_orbit := (7. if manual else 4.)*dt
	heading_eye += clampf(change*gain,-max_orbit,max_orbit)
	var radius := lerpf(Vector2(old.x,old.z).length(),target_radius,gain)
	global_position = p + Vector3(sin(heading_eye)*radius,lerpf(old.y,target.y,gain),cos(heading_eye)*radius)
	_clear_lens()

func _clear_lens() -> void:
	if _height_sampler.is_valid():
		var floor_y := float(_height_sampler.call(Vector2(global_position.x,global_position.z)))
		global_position.y = maxf(global_position.y,floor_y+.60)

# First try the requested boom; never compress it into Lúa or blindly interpolate
# through a moving curtain. If the rail is enclosed, orbit on the open side.
func _open_ray(pivot:Vector3,eye:Vector3)->bool:
	var span:=pivot.distance_to(eye)
	var steps:=clampi(ceili(span/.65),5,24)
	if camera_solid.is_valid():
		for i in range(1,steps+1):
			if bool(camera_solid.call(pivot.lerp(eye,float(i)/steps),.11)):return false
		return true
	for i in range(1,steps+1):
		var q:=pivot.lerp(eye,float(i)/steps)
		if q.y < float(_height_sampler.call(Vector2(q.x,q.z)))+.045: return false
		if _shell_sampler.is_valid() and bool(_shell_sampler.call(q,.11,0.)): return false
	return true

func _clear_crest(dt: float, p: Vector3, state: StringName) -> void:
	var open := 1.-smoothstep(.06,.32,_inside)
	if state == &"walk" or not _height_sampler.is_valid() or open <= 0.:
		_crest_timer = 0.
		return
	_crest_timer -= dt
	if _crest_timer <= 0.:
		_crest_timer = .095
		# Solve for the minimum eye height from each point on the sightline.
		# Keeping the previous eye height as a minimum makes the camera stick
		# above the water after a large crest has passed.
		var pivot := _body if _has_body else p+Vector3.UP*.88
		_crest_clearance = -8.
		for i in range(1,7):
			var u := i/7.
			var q := pivot.lerp(global_position,u)
			var h := float(_height_sampler.call(Vector2(q.x,q.z)))
			var margin := lerpf(.25,.70,u)
			var height := pivot.y + (h + margin - pivot.y)/u - p.y
			_crest_clearance = maxf(_crest_clearance,minf(12.,height))
	var lower := p.y + _crest_clearance
	global_position.y = lerpf(global_position.y,maxf(lower,global_position.y),open)

# Move the real eye along an arc. Choosing another clear candidate changes
# only the destination, never the pose a player is looking through this tick.
func _travel_eye(dt:float,p:Vector3,start:Vector3,goal:Vector3)->void:
	var old:=start-p
	var aim:=goal-p
	var old_radius:=maxf(2.4,Vector2(old.x,old.z).length())
	var aim_radius:=maxf(2.4,Vector2(aim.x,aim.z).length())
	var angle:=atan2(old.x,old.z)
	angle+=clampf(angle_difference(angle,atan2(aim.x,aim.z)),-3.8*dt,3.8*dt)
	var radius:=move_toward(old_radius,aim_radius,15.*dt)
	var h:=move_toward(old.y,aim.y,29.*dt)
	global_position=p+Vector3(sin(angle)*radius,h,cos(angle)*radius)

func _track_face(dt:float,p:Vector3,v:Vector3,state:StringName,from:Vector3)->void:
	var chest:=_body if _has_body else p+Vector3.UP*.88
	_arm_time-=dt
	if _arm_time<=0. or _phase_arm.is_zero_approx():
		_arm_time=.055
		var clear_width:=lerpf(1.,.51,smoothstep(-43.,-21.,p.z)*smoothstep(.10,.65,_inside))
		var open_length:=clampf(8.5*_zoom*clear_width,3.8,13.)
		# A hollow section can narrow faster than it widens; do not jump
		# between an open 9 m end and a 4 m end on consecutive probes.
		var wanted_arm:=minf(open_length,_arm_reach+.20)
		var option:=track_section.call(chest,-_rail*wanted_arm,.65,1.1) as Vector3
		var aim:=option
		if not _open_ray(chest,option):
			# Stay behind Lúa. Shortening along the same moving face keeps
			# both the player's horizon and the helm invariant.
			var found:=false
			for dx:float in [.79,.59,.43]:
				for offset:float in [.15,1.1,-.60,2.2]:
					option=track_section.call(chest,-_rail*maxf(2.6,wanted_arm*dx),offset,.52)
					if _open_ray(chest,option):
						aim=option;found=true;break
				if found:break
		_arm_reach=maxf(2.6,absf(aim.x-p.x))
		_phase_arm=aim-p
	var share:=smoothstep(.10,.52,absf(_flat(v).normalized().x))
	if _inside>.04:share=maxf(.85,share)
	var goal:Vector3=(global_position-p).lerp(_phase_arm,share)
	if goal.length_squared()<9.:goal=_phase_arm
	_travel_eye(dt,p,from,p+goal)

func advance(dt: float, p: Vector3, v: Vector3, state: StringName, heading: Vector3) -> void:
	if not _initialised or _last_target.distance_squared_to(p)>324.: reset_chase(p,heading,state)
	if dt <= 0.: return
	var riding := state == &"surf" or state == &"air"
	var travel := _flat(v)
	var speed := Vector2(v.x,v.z).length()
	var manual := _follow_heading(dt,heading,travel,speed,riding,state == &"air")
	_zoom = lerpf(_zoom,_zoom_goal,1.-exp(-3.3*dt))
	_wet_mix = lerpf(_wet_mix,float(state!=&"walk"),1.-exp(-2.8*dt))
	var rush := smoothstep(5.,16.,speed) if riding else 0.
	_speed_lens = lerpf(_speed_lens,rush,1.-exp(-2.2*dt))
	_air_mix = lerpf(_air_mix,float(state == &"air"),1.-exp(-5.*dt))
	if absf(travel.x) > .28: _rail = signf(travel.x)
	_read_face(dt,p,v,state,manual)
	var shift := p-_last_target
	var carry := Vector3(shift.x,lerpf(.65,.94,_inside)*shift.y,shift.z)
	var translated:=global_position+shift
	_place_eye(dt,p,carry,manual)
	if track_section.is_valid() and riding and not manual:
		_track_face(dt,p,v,state,translated)
	else:
		_clear_crest(dt,p,state)
		if state!=&"walk" and _shell_sampler.is_valid():
			_travel_eye(dt,p,translated,global_position)
	# Keep the landing patch in sight, then ease back towards the horizon.
	# In the hollow a short lead keeps the chest on-screen even at close zoom.
	var drop := _air_mix*(.22+.42*smoothstep(.15,5.,-v.y))
	var vertical := lerpf(1.15,.88,_inside)-drop
	var lead := Vector3.ZERO
	if riding and not manual:
		lead = travel.rotated(Vector3.UP,.16*_turn_rate)*minf(2.15,speed*.16)*(1.-.77*_inside)
	var look := p + Vector3.UP*vertical + lead
	_focus = (_focus+carry).lerp(look,1.-exp(-6.5*dt))
	var centre := p + Vector3.UP*.88
	var allowance := global_position.distance_to(centre)*lerpf(.27,.15,_inside)
	var look_dir:=(centre+(_focus-centre).limit_length(allowance)-global_position).normalized()
	var previous:=-global_basis.z
	var arc:=previous.angle_to(look_dir)
	# A narrow nearby opening can swing the look point farther than the boom
	# moved. Pan through that last correction; never snap the horizon.
	if arc>.0001:look_dir=previous.slerp(look_dir,minf(1.,4.5*dt/arc))
	look_at(global_position+look_dir,Vector3.UP)
	fov = lerpf(53.,57.,_wet_mix)+12.*_speed_lens+4.*_air_mix+5.*_inside
	_last_target = p


# The open-water zoom range would push the eye through the far wall of a
# curved barrel. Keep a third-person view inside the navigable section.
func _pocket_arm(distance: float) -> float:
	return maxf(2.2,distance*minf(1.18,_zoom))

func _find_pocket_eye(p:Vector3)->Vector3:
	var pivot:=_body if _has_body and _body.distance_squared_to(p)<4. else p+Vector3.UP*.88
	var old:=p+_pocket_offset
	if _shot_side != 0.:
		# Follow the water level at the existing end of the boom; inspect the
		# whole tube only if this deliberately sticky shoulder gets closed.
		var lens_x:=p.x+_shot_side*_pocket_arm(_shot_distance)
		var old_line:Vector3=pocket_line.call(lens_x,p.z)
		if is_finite(old_line.x):
			var z:=old_line.x+_water_side
			var height:=float(_height_sampler.call(Vector2(lens_x,z)))
			var candidate:=Vector3(lens_x,maxf(height+1.1,pivot.y-.32),z)
			if _visible(pivot,candidate,height):return candidate
	var default_eye:=pivot+Vector3(-_rail*_pocket_arm(4.),1.,0.)
	var sides:=[-_rail,_rail] if _shot_side==0. else [_shot_side,-_shot_side]
	for side:float in sides:
		var previous_arm := INF
		for distance:float in BOOM_LENGTHS:
			var arm := _pocket_arm(distance)
			if arm == previous_arm: continue
			previous_arm = arm
			var x:=p.x+side*arm
			var line:Vector3=pocket_line.call(x,p.z)
			if not is_finite(line.x):continue
			for lateral:float in FACE_OFFSETS:
				var z:=line.x+lateral
				var floor_y:=float(_height_sampler.call(Vector2(x,z)))
				var opt:=Vector3(x,maxf(floor_y+1.15,pivot.y-.32),z)
				if _visible(pivot,opt,floor_y):
					_shot_side=side
					_shot_distance=distance
					_water_side=lateral
					return opt
	return old if not _pocket_offset.is_zero_approx() else default_eye

func _clear_column(point: Vector3, floor_y: float) -> bool:
	if point.y < floor_y+.055: return false
	# Thin sheets can fall between ray samples. A single intersection gives
	# the underside directly, including on the far side of the curtain.
	if _roof_sampler.is_valid():
		if point.y > float(_roof_sampler.call(point.x,point.z))-.04: return false
	elif pocket_air.is_valid():
		var low := Vector3(point.x,floor_y+.55,point.z)
		if float(pocket_air.call(low)) > .035 and float(pocket_air.call(point)) < .002:
			return false
	return not _shell_sampler.is_valid() or not bool(_shell_sampler.call(point,.075,0.))

func _visible(pivot: Vector3, eye: Vector3, eye_floor: float) -> bool:
	# Reject a submerged lens before marching the rest of the boom.
	if not _clear_column(eye,eye_floor): return false
	var steps := clampi(ceili(pivot.distance_to(eye)/.68),5,16)
	for i in range(1,steps):
		var point := pivot.lerp(eye,float(i)/steps)
		var floor_y := float(_height_sampler.call(Vector2(point.x,point.z)))
		if not _clear_column(point,floor_y): return false
	return true
