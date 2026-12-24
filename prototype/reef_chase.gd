extends "res://presentation/chase_camera.gd"
## Default sandbox chase. The open-water boom orbits the rider on every heading;
## only a real barrel can temporarily pick a side shot to see under the lip.
const NO_TOUCH := -1
const LAND_REAR := 8.6
const WET_REAR := 9.2
const LAND_HEIGHT := 3.6
const WET_HEIGHT := 2.45
var _steer_touch := NO_TOUCH
var _look_touch := NO_TOUCH
var _look_mouse := false
var _manual_yaw := 0.0
var _look_hold := 0.0

var future_height: Callable
var _lift_next:=0.
var _rise:=0.
var _hold_open:=0.
var pocket_line: Callable
var pocket_air: Callable
var _shot_side := 0.
var _scout_in := 0.
var _crest_clearance:=0.
var _crest_timer:=0.
var _water_side:=0.
var _pocket_offset := Vector3.ZERO
var _rail := 1.
var _inside := 0.
var _wet_mix := 0.
var _speed_lens := 0.

func steering_heading() -> Vector3:
	# A fresh stroke starts in the view the player sees. A rescue shot inside
	# a tube is visual only: crossing the curtain must not reverse the controls.
	return _bearing() if _inside > .05 else _flat(-global_basis.z)

func _bearing() -> Vector3:
	return Vector3(-sin(_yaw),0.,-cos(_yaw))

func _open_offset() -> Vector3:
	return (-_bearing()*lerpf(LAND_REAR,WET_REAR,_wet_mix)
		+Vector3.UP*lerpf(LAND_HEIGHT,WET_HEIGHT,_wet_mix))*_zoom

func _clear_look() -> void:
	_steer_touch = NO_TOUCH
	_look_touch = NO_TOUCH
	_look_mouse = false
	_look_hold = 0.0

func _start_look() -> void:
	_manual_yaw = _yaw
	_look_hold = .9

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
	var drag := 0.0
	if event is InputEventScreenTouch and not event.pressed:
		if event.index == _steer_touch:
			_steer_touch = NO_TOUCH
			return # the rider owns this release
		if event.index != _look_touch: return
		_look_touch = NO_TOUCH
	elif event is InputEventScreenDrag and event.index == _look_touch:
		drag = event.relative.x
	elif _look_mouse and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
		_look_mouse = false
	elif _look_mouse and event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			drag = event.relative.x
		else:
			_look_mouse = false
	else: return
	var size := get_viewport().get_visible_rect().size
	_manual_yaw -= drag*TAU/maxf(1.,minf(size.x,size.y))
	get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_clear_look()

func reset_chase(p: Vector3, heading:Vector3=Vector3.FORWARD,state:StringName=&"walk")->void:
	super.reset_chase(p,heading,state)
	_clear_look()
	_wet_mix = float(state != &"walk")
	_inside = 0.; _speed_lens = 0.; _rise = 0.; _hold_open = 0.
	_pocket_offset = Vector3.ZERO
	_shot_side = 0.; _scout_in = 0.; _crest_timer = 0.; _lift_next = 0.
	global_position = p + _open_offset()
	_focus = p+Vector3.UP*1.35
	look_at(_focus); fov = lerpf(54.,60.,_wet_mix)

func advance(dt:float,p:Vector3,v:Vector3,state:StringName,heading:Vector3)->void:
	if not _initialised or _last_target.distance_squared_to(p)>324.: reset_chase(p,heading,state)
	if dt<=0.:return
	var riding:=state==&"surf" or state==&"air"
	var travel:=_flat(v)
	var dir:=_flat(heading)
	if riding and not travel.is_zero_approx():
		dir=travel if state==&"air" or dir.is_zero_approx() else travel.lerp(dir,.35).normalized()
	elif not travel.is_zero_approx() and dir.dot(travel)>-.15:
		dir=dir.lerp(travel,smoothstep(1.,8.,Vector2(v.x,v.z).length())*.34).normalized()
	var looking := _look_mouse or _look_touch != NO_TOUCH
	if not looking and Vector2(v.x,v.z).length_squared() > .64:
		_look_hold = maxf(0.,_look_hold-dt)
	if looking or _look_hold > 0.:
		dir = Vector3(-sin(_manual_yaw),0.,-cos(_manual_yaw))
	if not dir.is_zero_approx():
		var diff:=angle_difference(_yaw,atan2(-dir.x,-dir.z))
		var limit:=(5.8 if looking else (3.4 if riding else 2.85))*dt
		_yaw+=clampf(diff*(1.-exp(-(14. if looking else 6.)*dt)),-limit,limit)
	_zoom=lerpf(_zoom,_zoom_goal,1.-exp(-3.3*dt))
	_wet_mix=lerpf(_wet_mix,float(state!=&"walk"),1.-exp(-2.8*dt))
	_lift_next-=dt
	if riding and future_height.is_valid() and _lift_next<=0.:
		_lift_next=.1
		var horizon:=.40
		var dest:=p+Vector3(v.x,0.,v.z)*horizon
		_rise=clampf(float(future_height.call(dest,horizon))-p.y,0.,5.)
	elif not riding: _rise=0.
	if _rise>1.3 or v.y>5.: _hold_open=.65
	else: _hold_open=maxf(0.,_hold_open-dt)
	var lock_tube:=smoothstep(.05,.4,_tube)*(1.-smoothstep(.0,.4,_hold_open)) if state == &"surf" else 0.
	_inside=lerpf(_inside,lock_tube,1.-exp(-4.5*dt))
	if absf(travel.x)>.28: _rail=signf(travel.x)
	var eye:=p+_open_offset()
	if _hold_open>0.:eye.y=maxf(eye.y,p.y+1.6+_rise*.88)
	if _inside>.05 and pocket_line.is_valid():
		_scout_in-=dt
		if _scout_in<=0. or _pocket_offset.is_zero_approx():
			_scout_in=.12
			_pocket_offset=_find_pocket_eye(p)-p
		eye=eye.lerp(p+_pocket_offset,smoothstep(.04,.55,_inside))
	else:
		_pocket_offset=Vector3.ZERO
		_shot_side=0.0
	var shift:=p-_last_target
	var carry:=Vector3(shift.x,.65*shift.y,shift.z)
	var old:=global_position+carry-p
	var next:=eye-p
	var heading_eye:=atan2(old.x,old.z)
	var change:=angle_difference(heading_eye,atan2(next.x,next.z))
	var gain:=1.-exp(-(15. if looking else 8.)*dt)
	var max_orbit := (7. if looking else 4.)*dt
	heading_eye+=clampf(change*gain,-max_orbit,max_orbit)
	var radius:=lerpf(Vector2(old.x,old.z).length(),Vector2(next.x,next.z).length(),gain)
	global_position=p+Vector3(sin(heading_eye)*radius,lerpf(old.y,next.y,gain),cos(heading_eye)*radius)
	if _height_sampler.is_valid():
		var floor_y:=float(_height_sampler.call(Vector2(global_position.x,global_position.z)))
		global_position.y=maxf(global_position.y,floor_y+.60)
	# On crossing a crest Lúa can climb metres in a fraction of a second.
	# Lift the lens only enough for the line of sight to clear that ramp.
	# Inside a real hollow keep the low shoulder shot instead.
	if (riding or state==&"swim") and _height_sampler.is_valid():
		_crest_timer-=dt
		if _crest_timer<=0.:
			_crest_timer=.095
			var add_height:=0.
			for i in range(1,7):
				var u:=i/7.
				var q:=_body.lerp(global_position,u)
				var h:=float(_height_sampler.call(Vector2(q.x,q.z)))
				add_height=maxf(add_height,(h+.70-q.y)/u)
			_crest_clearance=clampf(add_height+global_position.y-p.y,-8.,12.)
		var open:=maxf(1.-smoothstep(.06,.32,_tube),smoothstep(.0,.4,_hold_open))
		var lower:=p.y+_crest_clearance
		global_position.y=lerpf(global_position.y,maxf(lower,global_position.y),open)
	var vertical:=lerpf(1.3,1.35,_wet_mix)
	var lead:=travel*minf(1.7,Vector2(v.x,v.z).length()*.13) if riding else Vector3.ZERO
	var look:=p+Vector3.UP*vertical+lead
	_focus=(_focus+carry).lerp(look,1.-exp(-5.3*dt))
	look_at(_focus,Vector3.UP)
	# A wider lens as the board gathers speed, eased so it never pumps.
	var rush:=smoothstep(6.,16.,Vector2(v.x,v.z).length()) if riding else 0.
	_speed_lens=lerpf(_speed_lens,rush,1.-exp(-1.8*dt))
	fov=lerpf(54.,60.,_wet_mix)+7.*_speed_lens
	_last_target=p


# Look along the hollow instead of retracting towards the foamball. A curved
# tube can hide the rider even if both the rider and the lens are in air.
func _find_pocket_eye(p:Vector3)->Vector3:
	var pivot:=_body
	var old:=p+_pocket_offset
	if not _pocket_offset.is_zero_approx():
		# Follow the water level at the existing end of the boom; inspect the
		# whole tube only if this deliberately sticky shoulder gets closed.
		var old_line:Vector3=pocket_line.call(old.x,p.z)
		if is_finite(old_line.x):
			var z:=old_line.x+_water_side
			var candidate:=Vector3(old.x,float(_height_sampler.call(Vector2(old.x,z)))+1.1,z)
			if _visible(pivot,candidate):return candidate
	var default_eye:=pivot+Vector3(-_rail*6.,1.,0.)
	var sides:=[-_rail,_rail] if _shot_side==0. else [_shot_side,-_shot_side]
	for side:float in sides:
		for distance:float in [7.,5.,3.5,2.5]:
			var x:=p.x+side*distance*_zoom
			var line:Vector3=pocket_line.call(x,p.z)
			if not is_finite(line.x):continue
			for lateral:float in [3.4,1.35,0.,-.65]:
				var z:=line.x+lateral
				var floor_y:=float(_height_sampler.call(Vector2(x,z)))
				var opt:=Vector3(x,floor_y+1.15,z)
				if _visible(pivot,opt):
					_shot_side=side
					_water_side=lateral
					return opt
	return old if not _pocket_offset.is_zero_approx() else default_eye

func _visible(pivot:Vector3,eye:Vector3)->bool:
	for i in range(1,12):
		var point:=pivot.lerp(eye,i/11.)
		var floor_y:=float(_height_sampler.call(Vector2(point.x,point.z)))
		# A thin falling sheet can fit between probe points. While the column
		# is roofed we must stay underneath it, not look through its outer side.
		if point.y<floor_y+.055 or _shell_sampler.call(point,.075,0.) or (pocket_air.call(Vector3(point.x,floor_y+.55,point.z))>.035 and pocket_air.call(point)<.002):
			return false
	return true
