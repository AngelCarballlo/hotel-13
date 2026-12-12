extends SceneTree

const Run = preload("res://escape/escape_run.gd")
var failures := 0

func expect(active: bool, label: String) -> void:
	if not active:
		failures += 1
		printerr("FAIL: ",label)

func _initialize() -> void:
	var service := Run.new()
	service._load_floor(1)
	var reset := service.marker("F")
	if reset==Run.NONE:
		expect(false,"The lobby has a readable emergency reset in addition to the east breaker")
		quit(1)
		return
	var quiet := service.marker("P")
	var west := service.path(service.player,reset)
	var east := service.path(service.player,quiet)
	expect(not west.is_empty() and not east.is_empty() and west.size()+5<=east.size(),"The loud service route meaningfully saves walking")
	expect(not service.interact(reset),"No service reset from across the lobby")
	service.player = reset+Vector2i.DOWN
	service.enemy = reset + Vector2i.RIGHT*2
	expect(service.action_at(reset)=="emergency_power","The service reset has a distinct action")
	expect(service.interact(reset) and service.power and service.action_at(service.goal())=="exit","The service switch lifts the same street shutter")
	expect(service.forced_sound and service.heard_target==reset and service.noise_time>=3.0,"The noise calls the watcher to this exact switch")
	expect(not service.interact(reset) and service.action_at(quiet)=="","Neither switch can be used again")
	for i in range(24):
		service.tick(.1)
		if not service.end_state.is_empty():
			break
	expect(service.end_state=="caught","Lingering at the loud switch is a real risk")
	var ordinary := Run.new()
	ordinary._load_floor(1)
	ordinary.player = ordinary.marker("P")
	expect(ordinary.interact(ordinary.player) and ordinary.power and not ordinary.forced_sound,"The regular breaker still works without the emergency alarm")
	expect(ordinary.action_at(ordinary.marker("F"))=="","The emergency panel stays quiet after the normal breaker")
	print("Hotel 13 service route: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
