extends RefCounted
## Tracks rides (surf and air time between falls) and keeps the best one.
## No node, no timers: the owner calls begin/advance/end from the fixed clock.

const MIN_RIDE := 2.0 # Seconds. Shorter pops onto the board are not a wave.
const SECTION := "records"

var active := false
var rides := 0
var last: Dictionary = {}
var best: Dictionary = {}

var _duration := 0.0
var _distance := 0.0
var _top_speed := 0.0
var _previous := Vector3.ZERO
var _has_previous := false


func begin_ride() -> void:
	if active:
		return
	active = true
	_duration = 0.0
	_distance = 0.0
	_top_speed = 0.0
	_has_previous = false


func advance(delta: float, position: Vector3, speed: float) -> void:
	if not active or delta <= 0.0:
		return
	_duration += delta
	_top_speed = maxf(_top_speed, speed)
	var flat := Vector3(position.x, 0.0, position.z)
	if _has_previous:
		_distance += flat.distance_to(_previous)
	_previous = flat
	_has_previous = true


## Closes the ride. Returns its result, or an empty Dictionary when it was too short.
func end_ride() -> Dictionary:
	if not active:
		return {}
	active = false
	if _duration < MIN_RIDE:
		return {}
	rides += 1
	last = {"duration": _duration, "distance": _distance, "top_speed": _top_speed}
	if best.is_empty() or _distance > float(best.distance):
		best = last.duplicate()
	return last


func describe(record: Dictionary) -> String:
	if record.is_empty():
		return ""
	return "%.1f s · %d m · %.1f m/s" % [record.duration, roundi(record.distance), record.top_speed]


## Two lines for the pause menu; empty before the first ride.
func summary() -> String:
	if best.is_empty():
		return ""
	var lines: PackedStringArray = []
	if not last.is_empty():
		lines.append("Última ola: %s" % describe(last))
	lines.append("Mejor ola: %s" % describe(best))
	return "\n".join(lines)


func save(path: String) -> Error:
	var file := ConfigFile.new()
	file.set_value(SECTION, "rides", rides)
	for key in ["duration", "distance", "top_speed"]:
		file.set_value(SECTION, "best_" + key, float(best.get(key, 0.0)))
	return file.save(path)


func load_from(path: String) -> void:
	var file := ConfigFile.new()
	if file.load(path) != OK:
		return
	rides = maxi(0, int(file.get_value(SECTION, "rides", 0)))
	var loaded := {}
	for key in ["duration", "distance", "top_speed"]:
		var value = file.get_value(SECTION, "best_" + key, 0.0)
		loaded[key] = maxf(0.0, float(value)) if typeof(value) in [TYPE_FLOAT, TYPE_INT] else 0.0
	if float(loaded.duration) > 0.0:
		best = loaded
