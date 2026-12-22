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
var _arcade:=false
var _accent:AudioStreamPlayer
var _reward_tone:AudioStreamWAV
var _reward_cooldown:=0.
var _rail_pitch:=1.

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
	if _arcade:
		_accent=_player("ArcadeAccent",BOARD)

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

func set_arcade_mode(enabled:bool) -> void:
	_arcade=enabled
	if not is_node_ready():
		return
	if enabled and _accent==null:
		_accent=_player("ArcadeAccent",BOARD)
	if not enabled and _accent!=null:
		_accent.stop()
		_layers[2].pitch_scale=1.

## One short accent for a real milestone, not a sound on every score tick.
func play_reward(strength:float=1.) -> void:
	if not _arcade or not _armed or _muted or _accent==null or _reward_cooldown>0. or _last_state==&"wipeout":
		return
	if _reward_tone==null:
		_reward_tone=_make_reward_tone()
	_reward_cooldown=.72
	_play_accent(_reward_tone,lerpf(-14.,-10.5,clampf(strength,0.,1.)),1.)

func _make_reward_tone() -> AudioStreamWAV:
	const RATE:=16000
	var pcm:=PackedByteArray()
	pcm.resize(2*2560)
	# Two overlapping notes, with short ramps to keep both ends click-free.
	for i in 2560:
		var t:=float(i)/RATE
		var second:=maxf(t-.048,0.)
		var envelope:=smoothstep(0.,.008,t)*(1.-smoothstep(.028,.115,t))
		var tail:=smoothstep(0.,.007,second)*(1.-smoothstep(.035,.112,second))
		var a:=.29*envelope*sin(TAU*440.*t)
		var b:=.30*tail*(sin(TAU*659.255*second)+.16*sin(TAU*1318.51*second))
		pcm.encode_s16(i*2,roundi(32767.*(a+b)))
	var tone:=AudioStreamWAV.new()
	tone.format=AudioStreamWAV.FORMAT_16_BITS
	tone.mix_rate=RATE
	tone.data=pcm
	return tone

func _play_accent(clip:AudioStream,db:float,pitch:float) -> void:
	_accent.stream=clip
	_accent.volume_db=db
	_accent.pitch_scale=pitch
	_accent.play()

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
		if _accent!=null:
			_accent.stop()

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
	if _arcade:
		_reward_cooldown=maxf(0.,_reward_cooldown-delta)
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
	if _arcade:
		# Open-water speed and edge pressure read differently; the tube has
		# its own sustained room instead of an alert on every lip crossing.
		rail*=1.+_lean*.26
		wash*=1.-.27*_charge
		_rail_pitch=lerpf(_rail_pitch,.88+.25*zoom+.06*_lean,1.-exp(-delta/.16))
		if absf(_layers[2].pitch_scale-_rail_pitch)>.007:
			_layers[2].pitch_scale=_rail_pitch
	_mix(0,bed,delta,.21)
	_mix(1,wash,delta,.21)
	_mix(2,rail,delta,.13)
	_mix(3,room,delta,.14)
	if falling and _last_state!=&"wipeout":
		_entry.volume_db=-8.5 if _arcade else -3.8
		if _arcade:
			_accent.stop()
			_board.stop()
		_entry.play()
	elif _board_impulse>0. and not falling:
		var weight:=smoothstep(45.,420.,_board_impulse)
		_board.volume_db=lerpf(-16.,-8.5,weight) if _arcade else lerpf(-12.,-2.8,weight)
		_board.pitch_scale=lerpf(1.16,.85,weight)
		_board.play()
	_board_impulse=0.
	if _arcade and not falling and not _accent.playing:
		if state==&"air" and _last_state==&"surf":
			_play_accent(BOARD,-15.5,1.58)
		elif state==&"surf" and _last_state==&"wipeout":
			_play_accent(BOARD,-17.5,1.20)
	if ashore and speed>.45:
		_stride+=delta*minf(speed,5.9)
		if _stride>.91:
			_stride=fmod(_stride,.91)
			_step_index+=1
			_step.stream=STEP_WET if _listener.z<3.25 else STEP_DRY
			_step.pitch_scale=1.+.064*sin(float(_step_index)*2.39996)
			_step.volume_db=(-13. if _arcade else -7.8)+.65*cos(float(_step_index)*.91)
			_step.play()
	else:
		_stride=.55
		if _arcade and _last_state==&"walk":
			_step.stop()
	var ceiling:=1.
	if _arcade:
		# Peak-sum headroom while natural transients overlap. The expensive
		# mix is still four prerecorded loops; no new per-frame DSP or nodes.
		var reserve:=_voice_gain(_board)+_voice_gain(_entry)+_voice_gain(_step)+_voice_gain(_accent)
		var ambient:=_gains[0]+_gains[1]+_gains[2]+_gains[3]
		ceiling=minf(1.,maxf(.0001,.94-reserve)/maxf(.0001,ambient))
	for i in _layers.size():
		_layers[i].volume_db=linear_to_db(maxf(.0001,_gains[i]*ceiling))
	_last_state=state

func _voice_gain(player:AudioStreamPlayer) -> float:
	return db_to_linear(player.volume_db) if player.playing else 0.

func _mix(index:int,target:float,delta:float,time:float) -> void:
	_gains[index]=lerpf(_gains[index],target,1.-exp(-maxf(delta,0.)/time))
