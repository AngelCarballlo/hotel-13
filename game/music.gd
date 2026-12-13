extends Node
## Four sparse stereo beds, phase-linked so that a pressure change keeps time.

const TRACKS := {
	"lobby": "res://art/score/lobby.ogg",
	"desk": "res://art/score/desk.ogg",
	"midnight": "res://art/score/midnight.ogg",
	"report": "res://art/score/report.ogg",
}
const CROSSFADE := 0.84
const DUCK := 0.27

var cue := ""
var enabled := true
var duck_remaining := 0.0
var duck_gain := 1.0
var channel: Dictionary = {}
var level: Dictionary = {}
var resume_at := 0.0

func _ready() -> void:
	for key: String in TRACKS:
		var player := AudioStreamPlayer.new()
		player.name = key.capitalize()
		player.volume_linear = 0.0
		add_child(player)
		channel[key] = player
		level[key] = 0.0

func switch_to(next: String) -> void:
	if next == cue:
		return
	_remember_phase()
	cue = next
	_begin()

func _remember_phase() -> void:
	var current: AudioStreamPlayer = channel.get(cue)
	if is_instance_valid(current) and current.playing:
		resume_at = current.get_playback_position()

func _begin() -> void:
	if not enabled or cue.is_empty() or DisplayServer.get_name() == "headless":
		return
	var player: AudioStreamPlayer = channel[cue]
	if not player.stream:
		var stream := load(TRACKS[cue]) as AudioStreamOggVorbis
		if not stream:
			return
		stream.loop = true
		player.stream = stream
	if not player.playing:
		player.play(resume_at)

func set_enabled(next: bool) -> void:
	if next == enabled:
		return
	enabled = next
	if enabled:
		_begin()
	else:
		_remember_phase()
		silence_now()

func silence_now() -> void:
	duck_remaining = 0.0
	duck_gain = 1.0
	for key: String in channel:
		var player: AudioStreamPlayer = channel[key]
		player.stop()
		player.volume_linear = 0.0
		level[key] = 0.0

func duck(seconds: float) -> void:
	duck_remaining = maxf(duck_remaining,seconds)

func _process(delta: float) -> void:
	duck_remaining = maxf(0.0,duck_remaining-delta)
	var target_duck := DUCK if duck_remaining > 0 else 1.0
	duck_gain = move_toward(duck_gain,target_duck,delta * (13.0 if duck_remaining > 0 else 2.4))
	for key: String in channel:
		var player: AudioStreamPlayer = channel[key]
		var wanted := 1.0 if enabled and cue == key else 0.0
		var previous: float = level[key]
		if wanted==0.0 and previous==0.0 and not player.playing:
			continue
		var amount := move_toward(previous,wanted,delta/CROSSFADE)
		level[key] = amount
		player.volume_linear = smoothstep(0.0,1.0,amount)*duck_gain
		if wanted == 0.0 and amount == 0.0 and player.playing:
			player.stop()

func _exit_tree() -> void:
	for player: AudioStreamPlayer in channel.values():
		player.stop()
		player.stream = null
	channel.clear()
