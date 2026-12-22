extends SceneTree
## Ride bookkeeping and persistence. Pure logic, no renderer.

const Stats := preload("res://ui/session_stats.gd")

var failures: PackedStringArray = []

func check(condition: bool, detail: String) -> void:
	if not condition:
		failures.append(detail)

func ride(s: RefCounted, seconds: float, speed: float) -> Dictionary:
	s.begin_ride()
	var t := 0.0
	while t < seconds:
		s.advance(0.1, Vector3(speed * t, 5.0, 0.0), speed)
		t += 0.1
	return s.end_ride()

func _initialize() -> void:
	var s := Stats.new()
	check(s.summary() == "", "no summary before any ride")
	check(s.end_ride().is_empty(), "ending without a ride is a no-op")

	check(ride(s, 1.0, 5.0).is_empty() and s.rides == 0, "a pop shorter than the minimum is not a wave")

	var first := ride(s, 10.0, 6.0)
	check(not first.is_empty() and s.rides == 1, "a real ride is counted")
	check(absf(first.duration - 10.0) < 0.2, "duration is the sum of fixed steps")
	check(absf(first.distance - 6.0 * 9.9) < 1.0, "distance is horizontal path length, ignoring height")
	check(is_equal_approx(first.top_speed, 6.0), "top speed is the maximum seen")

	var shorter := ride(s, 4.0, 3.0)
	check(s.best.distance == first.distance and s.last.distance == shorter.distance, "best survives a worse ride")
	var longer := ride(s, 12.0, 8.0)
	check(s.best.distance == longer.distance, "a longer ride replaces the best")
	check(s.summary().contains("Última ola") and s.summary().contains("Mejor ola"), "summary shows last and best")

	s.begin_ride(); s.begin_ride()
	check(s.active, "begin twice keeps one ride")
	s.end_ride()

	var path := "user://qa-surf-records-%d.cfg" % Time.get_ticks_usec()
	check(s.save(path) == OK, "records save")
	var loaded := Stats.new()
	loaded.load_from(path)
	check(loaded.rides == s.rides, "ride count persists")
	check(absf(float(loaded.best.distance) - float(s.best.distance)) < 0.001, "best persists")
	check(loaded.last.is_empty() and loaded.summary().begins_with("Mejor ola"), "loaded best shows without a last ride")

	# Corrupt or hostile files never crash or go negative.
	var bad := ConfigFile.new()
	bad.set_value("records", "rides", -5)
	bad.set_value("records", "best_duration", "nope")
	bad.set_value("records", "best_distance", -9.0)
	bad.save(path)
	var safe := Stats.new()
	safe.load_from(path)
	check(safe.rides == 0 and safe.best.is_empty(), "invalid records are ignored")
	var missing := Stats.new()
	missing.load_from("user://does-not-exist.cfg")
	check(missing.best.is_empty(), "missing file is fine")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	if failures.is_empty():
		print("session_stats: ok")
		quit(0)
	else:
		for f in failures: printerr("FAIL: ", f)
		quit(1)
