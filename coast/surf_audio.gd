extends Node
## Short, independently looping stereo recordings synthesized offline, not per device.
## No autoplay or AudioEffect dependencies: Web's single-thread/sample mode is supported.
const SEA := preload("res://coast/assets/sea.ogg")
const SHORE := preload("res://coast/assets/shore.ogg")
const RAIL := preload("res://coast/assets/rail.ogg")
const TUBE := preload("res://coast/assets/tube.ogg")
const ENTRY := preload("res://coast/assets/entry.ogg")
const BOARD := preload("res://coast/assets/board_water.ogg")
const STEP_WET := preload("res://coast/assets/step_wet.ogg")
const STEP_DRY := preload("res://coast/assets/step_dry.ogg")

var _layers: Array[AudioStreamPlayer]=[]
var _gains:=PackedFloat32Array([0.,0.,0.,0.])
var _entry:AudioStreamPlayer
var _board:AudioStreamPlayer
var _board_impulse:=0.
var _break_wash:=0.
var _plunge_wash:=0.
var _listener:=Vector3.ZERO
var _step:AudioStreamPlayer
var _armed:=false
var _muted:=false
var _last_state:StringName=&""
var _stride:=0.
var _step_index:=0
var _lean:=0.
var _charge:=0.

func _ready() -> void:
	name="SurfAudio"
	for spec in [["Sea",SEA],["Shore",SHORE],["Rail",RAIL],["Tube",TUBE]]:
		var stream:AudioStreamOggVorbis=spec[1].duplicate()
		stream.loop=true
		var p:=_player(spec[0],stream)
		_layers.append(p)
	_entry=_player("Entry",ENTRY)
	_board=_player("BoardContact",BOARD)
	_step=_player("Foot",STEP_DRY)

func _player(label:String, clip:AudioStream) -> AudioStreamPlayer:
	var p:=AudioStreamPlayer.new()
	p.name=label
	p.stream=clip
	p.volume_db=-80.
	add_child(p)
	return p

func start() -> void:
	if _armed: return
	_armed=true
	if not _muted:
		for p in _layers: p.play()

func set_muted(value:bool) -> void:
	if _muted==value: return
	_muted=value
	if not _armed: return
	for p in _layers:
		if value:
			p.stream_paused=true
		elif p.playing or p.stream_paused:
			p.stream_paused=false
		else:
			p.play()
	if value:
		_board_impulse=0.
		_break_wash=0.
		_plunge_wash=0.
		_board.stop()
		_entry.stop()
		_step.stop()

## Optional extra texture from the rider; advance still works without this hook.
func set_motion_context(pos:Vector3,lean:float=0.,charge:float=0.) -> void:
	_listener=pos
	_lean=clampf(absf(lean),0.,1.)
	_charge=clampf(charge,0.,1.)

## Queue the actual impulse; the rider decides clean landing versus wipeout later in the same tick.
func board_entry(_point:Vector3,_velocity:Vector3,impulse:float,_flight:float) -> void:
	if _armed and not _muted:
		_board_impulse=maxf(_board_impulse,impulse)

## The breaker sends one hit per crest section. Combine them into one wash envelope:
## no per-section players, and a denser mesh must not create a louder crash.
func break_reentry(point:Vector3,velocity:Vector3,spread:float,impulse:float,_age:float) -> void:
	if not _armed or _muted: return
	var distance:=_listener.distance_to(point)
	var near:=1.-smoothstep(3.,25.,distance)
	var strength:=smoothstep(3.,200.,impulse/maxf(.25,spread))
	var hit:=near*strength
	_break_wash=maxf(_break_wash,hit)
	# Deeper plunges leave a longer wash, not another overlapping impact clip.
	_plunge_wash=maxf(_plunge_wash,hit*smoothstep(7.,11.,-velocity.y))

func advance(delta:float,state:StringName,speed:float,near_breaker:float) -> void:
	if not _armed or _muted:
		_last_state=state
		return
	var falling:=state==&"wipeout"
	var ashore:=state==&"walk"
	var zoom:=smoothstep(.85,12.,speed)
	var cavity:=smoothstep(.12,.87,clampf(near_breaker,0.,1.)) if state==&"surf" else 0.
	var shore_proximity:=clampf(1.-absf(_listener.z)/45.,.08,1.)
	var bed:=.36 if not falling else .052
	var wash:=(.36*shore_proximity+.07+.32*maxf(_break_wash,_plunge_wash))*(1.-.77*cavity)
	_break_wash*=exp(-delta/.64)
	_plunge_wash*=exp(-delta/1.26)
	var rail:=(.11+.54*zoom+_lean*.08)*(1.-.64*cavity)*(1.-.20*_charge) if state==&"surf" else 0.
	if state==&"swim": rail=.075+.06*zoom
	if state==&"air": rail=.039*zoom
	if falling: wash*=.06
	var room:=.57*cavity
	if falling: room=.38
	_mix(0,bed,delta,.21)
	_mix(1,wash,delta,.21)
	_mix(2,rail,delta,.13)
	_mix(3,room,delta,.14)
	if falling and _last_state!=&"wipeout":
		_entry.volume_db=-3.8
		_entry.play()
	elif _board_impulse>0. and not falling:
		var weight:=smoothstep(45.,420.,_board_impulse)
		_board.volume_db=lerpf(-12.0,-2.8,weight)
		_board.pitch_scale=lerpf(1.16,.85,weight)
		_board.play()
	_board_impulse=0.
	if ashore and speed>.45:
		_stride+=delta*minf(speed,5.9)
		if _stride>.91:
			_stride=fmod(_stride,.91)
			_step_index+=1
			_step.stream=STEP_WET if _listener.z<3.25 else STEP_DRY
			_step.pitch_scale=1.+.064*sin(float(_step_index)*2.39996)
			_step.volume_db=-7.8+.65*cos(float(_step_index)*.91)
			_step.play()
	else:
		_stride=.55
	_last_state=state

func _mix(index:int,target:float,delta:float,time:float) -> void:
	_gains[index]=lerpf(_gains[index],target,1.-exp(-maxf(delta,0.)/time))
	_layers[index].volume_db=linear_to_db(maxf(.0001,_gains[index]))
