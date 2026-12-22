extends RefCounted
## Picks a 3D render scale from measured frame times. Pure logic: the owner feeds
## frame deltas and applies `scale` to the viewport, so it runs headless in tests.
##
## A capped game always measures ~budget, so frame time alone never proves there
## is headroom. After a calm spell we therefore *probe* one step up; if the next
## windows are slow we step back down and wait twice as long before probing again.

const MIN_SCALE := 0.6
const COMPACT_NORMAL_FLOOR := 0.75
const COMPACT_EMERGENCY_FRAME := 1.0 / 28.0
const MAX_SCALE := 1.0
const START_SCALE := 0.85
const STEP := 0.05
const WINDOW := 1.0          # Seconds of samples behind each decision.
const HITCH := 0.25          # Longer frames are a pause or a tab switch, not load.
const SLOW_RATIO := 1.12     # Window average over budget * ratio is a slow window.
const VERY_SLOW_RATIO := 1.5 # Drop two steps at once, a clearly overloaded device.
const MIN_COOLDOWN := 8.0
const MAX_COOLDOWN := 64.0
const SETTLED_WINDOWS := 2   # Good windows after a probe before it counts as kept.

var scale := START_SCALE
var budget := 1.0 / 60.0
var compact := false

var _time := 0.0
var _frames := 0
var _calm := 0.0
var _cooldown := MIN_COOLDOWN
var _probing := false
var _good_after_probe := 0


func set_frame_cap(fps: int) -> void:
	budget = 1.0 / float(maxi(fps, 1))
	_clear_window()


func reset(start := START_SCALE) -> void:
	scale = clampf(start, MIN_SCALE, MAX_SCALE)
	_cooldown = MIN_COOLDOWN
	_calm = 0.0
	_probing = false
	_good_after_probe = 0
	_clear_window()


## Feed one frame's delta in seconds. Returns true when `scale` changed.
func observe(delta: float) -> bool:
	if delta <= 0.0:
		return false
	if delta > HITCH:
		# Do not let a pause or hitch poison the running window.
		_clear_window()
		return false
	_time += delta
	_frames += 1
	if _time < WINDOW:
		return false
	var average := _time / float(_frames)
	_clear_window()
	if average > budget * SLOW_RATIO:
		return _slow_window(average)
	return _good_window()


func _slow_window(average: float) -> bool:
	_calm = 0.0
	if _probing:
		# The probe failed: back off before trying that scale again.
		_cooldown = minf(_cooldown * 2.0, MAX_COOLDOWN)
		_probing = false
	var drop := STEP * (2.0 if average > budget * VERY_SLOW_RATIO else 1.0)
	# Render normally at >=360px of a 480px cap. Only a genuinely sluggish
	# window can spend more image quality; a slow window must never raise scale.
	var floor_scale := COMPACT_NORMAL_FLOOR if compact and average < COMPACT_EMERGENCY_FRAME else MIN_SCALE
	return _apply(maxf(scale - drop, minf(scale, floor_scale)))


func _good_window() -> bool:
	if _probing:
		_good_after_probe += 1
		if _good_after_probe >= SETTLED_WINDOWS:
			_probing = false
			_cooldown = maxf(MIN_COOLDOWN, _cooldown * 0.5)
	_calm += WINDOW
	if _calm >= _cooldown and scale < MAX_SCALE - 0.0001:
		_calm = 0.0
		_probing = true
		_good_after_probe = 0
		return _apply(scale + STEP)
	return false


func _apply(value: float) -> bool:
	var next := snappedf(clampf(value, MIN_SCALE, MAX_SCALE), 0.01)
	if is_equal_approx(next, scale):
		return false
	scale = next
	return true


func _clear_window() -> void:
	_time = 0.0
	_frames = 0
