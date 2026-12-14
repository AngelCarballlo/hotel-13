extends RefCounted

const FLOOR_NAMES := ["LAVANDERÍA","VESTÍBULO","ALA CERRADA"]
# # wall, C quiet carpet, H linen refuge, + swinging door, L pool of light, V service panel.
const MAPS := [
	[
		"#############",
		"#..K##......#",
		"#..L..+...C.#",
		"###...##....#",
		"#...H.##.M..#",
		"#..#..#.....#",
		"#..##...###.#",
		"#.....#.....#",
		"#C.#.C#..B..#",
		"#..#..#.....#",
		"#..+..C.....#",
		"#..##.#..#..#",
		"#.....#..#..#",
		"#..B..#.....#",
		"#.....####D##",
		"#..H......L.#",
		"#..@....C...#",
		"#############",
	],
	[
		"#############",
		"#E..L...##..#",
		"###....+....#",
		"#..H...#..P.#",
		"#..#...#....#",
		"#..#...#....#",
		"#..#...#..B.#",
		"#..+.R.##...#",
		"#..#VM..#...#",
		"#......+#...#",
		"#.FL.#......#",
		"#....#..##..#",
		"#.H..#..##..#",
		"#...B+..C...#",
		"#....###....#",
		"#...H.....L.#",
		"#...@.......#",
		"#############",
	],
	[
		"#############",
		"#############",
		"#############",
		"#############",
		"#############",
		"#####.T.#####",
		"#####...#####",
		"#####...#####",
		"###.....#####",
		"###C##L.....#",
		"###C##L.M...#",
		"###H##..#####",
		"###C##..#####",
		"###.....#####",
		"#####...#####",
		"#####...#####",
		"#####Q@.#####",
		"#############",
	],
]
const PATROLS := [
	[Vector2i(9,4),Vector2i(11,5),Vector2i(11,8),Vector2i(8,10),Vector2i(7,6),Vector2i(7,2)],
	[Vector2i(5,8),Vector2i(6,5),Vector2i(4,3),Vector2i(3,8),Vector2i(3,13),Vector2i(7,13)],
	[Vector2i(8,10),Vector2i(10,10),Vector2i(10,9),Vector2i(8,9),Vector2i(6,9)],
]
const DIRECTIONS := [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const NONE := Vector2i(-1,-1)
const LEDGER_WAIT := .68
const LEDGER_QUIET_WAIT := 1.10
const LEDGER_HOLD_INTENT := .25
const DOOR_EASE_WAIT := .60
const BELL_DELAY := .95
const WINDABLE_BELL := Vector2i(4,13)
const LAUNDRY_WINDABLE_BELL := Vector2i(3,13)
const LINEN_CROSSOVER := Vector2i(5,11)
enum TargetSignal { NONE, NOISE, LURE, SIGHT }
var level := 0
var player := Vector2i.ZERO
var enemy := Vector2i.ZERO
var facing := Vector2i.DOWN
var enemy_facing := Vector2i.DOWN
var heard_target := NONE
var target_signal := TargetSignal.NONE
var _lead := ""
var capture_cause := ""
var noise_time := 0.0
var forced_sound := false
var visible_watch := false
var patrol_index := 0
var enemy_clock := 0.0
var has_key := false
var has_ledger := false
var linen_crossover := false
var returning_to_street := false
var ledger_time := 0.0
var easing_door := NONE
var easing_left := 0.0
var winding_bell := false
var armed_bell := NONE
var bell_left := 0.0
var power := false
var started := false
var end_state := ""
var event := ""
var serial := 0
var doors: Dictionary = {}
var spent_bells: Dictionary = {}
var marker_map: Dictionary = {}

func _init() -> void:
	_load_floor(0)

func _load_floor(which: int) -> void:
	level = which
	returning_to_street = false
	cancel_easing_door()
	armed_bell = NONE
	bell_left = 0.0
	marker_map.clear()
	for y in range(MAPS[level].size()):
		var row: String = MAPS[level][y]
		for x in range(row.length()):
			var key := row[x]
			if key not in marker_map:
				var found: Array[Vector2i] = []
				marker_map[key] = found
			marker_map[key].append(Vector2i(x,y))
	player = marker("@")
	enemy = marker("M")
	facing = Vector2i.UP
	enemy_facing = Vector2i.DOWN
	heard_target = NONE
	target_signal = TargetSignal.NONE
	_lead = ""
	capture_cause = ""
	noise_time = 0.0
	forced_sound = false
	visible_watch = false
	patrol_index = 0
	enemy_clock = .45
	doors.clear()
	spent_bells.clear()
	started = false
	ledger_time = 0.0
	end_state = ""
	emit_event("floor")

func follow_ledger() -> bool:
	if end_state!="escaped" or not has_ledger:
		return false
	_load_floor(2)
	return true

func return_from_room(signed_dispatch := false) -> bool:
	if end_state!="room13" or level!=2:
		return false
	linen_crossover = signed_dispatch
	returning_to_street = true
	end_state = ""
	started = false
	emit_event("return_from_room")
	return true

func marker(what: String) -> Vector2i:
	var positions := markers(what)
	return positions[0] if not positions.is_empty() else NONE

func markers(what: String) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	if marker_map.has(what):
		return marker_map[what]
	return found

func cell(at: Vector2i) -> String:
	if at.y < 0 or at.y >= MAPS[level].size() or at.x < 0 or at.x >= 13:
		return "#"
	if level==2 and linen_crossover:
		if at==LINEN_CROSSOVER:
			return "V"
		if at==LINEN_CROSSOVER+Vector2i.LEFT:
			return "C"
	return MAPS[level][at.y][at.x]

func goal() -> Vector2i:
	return marker("D" if level == 0 else "E")

func hiding() -> bool:
	return cell(player) == "H"

func soft_floor(at: Vector2i) -> bool:
	return cell(at) in ["C","H"]

func walkable(at: Vector2i, ghost := false) -> bool:
	var tile := cell(at)
	return tile != "#" and (tile not in ["+","V"] or doors.has(at)) and (not ghost or tile != "H")

func dist(a: Vector2i,b: Vector2i) -> int:
	return absi(a.x-b.x)+absi(a.y-b.y)

func walk(direction: Vector2i) -> bool:
	if not end_state.is_empty() or direction not in DIRECTIONS:
		return false
	cancel_easing_door()
	facing = direction
	var soon := player+direction
	if not walkable(soon):
		return false
	started = true
	ledger_time = 0.0
	player = soon
	if not soft_floor(player) and not forced_sound and dist(enemy,player)<=4:
		_hear(player,1.08)
	if player == enemy and not hiding():
		lose()
	else:
		_refresh_watch()
	return true

func is_lit(at: Vector2i) -> bool:
	for lamp: Vector2i in markers("L"):
		if dist(lamp,at)<=2 and (lamp.x==at.x or lamp.y==at.y) and clear_ray(lamp,at):
			return true
	return level==1 and power and at.y<=5

func action_at(at: Vector2i) -> String:
	match cell(at):
		"K": return "" if has_key else "key"
		"+","V":
			if not doors.has(at):
				return "door"
			return "" if at==player or at==enemy else "shut"
		"B": return "" if spent_bells.has(at) else "bell"
		"P": return "" if power else "power"
		"F": return "" if power else "emergency_power"
		"H": return "listen"
		"T": return "room13"
		"Q": return "leave_wing"
		"R": return "" if has_ledger else ("ledger_opening" if ledger_time>0.0 else "ledger")
		"D","E": return "exit" if (has_key if level==0 else power) else "locked"
		_: return ""

func nearby() -> Vector2i:
	var candidates: Array[Vector2i] = [player+facing,player]
	for dir in DIRECTIONS:
		if dir!=facing:
			candidates.append(player+dir)
	for at in candidates:
		var action := action_at(at)
		if not action.is_empty() and action!="listen":
			return at
	return player if hiding() else NONE

func begin_easing_door(at: Vector2i) -> bool:
	if not end_state.is_empty() or easing_door!=NONE or dist(player,at)!=1 or action_at(at)!="door":
		return false
	easing_door = at
	easing_left = DOOR_EASE_WAIT
	started = true
	return true

func begin_quiet_search(at: Vector2i) -> bool:
	if not end_state.is_empty() or easing_door!=NONE or dist(player,at)>1 or action_at(at)!="ledger":
		return false
	easing_door = at
	easing_left = LEDGER_QUIET_WAIT
	started = true
	return true

func quiet_search_held() -> bool:
	return action_at(easing_door)=="ledger" and LEDGER_QUIET_WAIT-easing_left>=LEDGER_HOLD_INTENT

func ease_total() -> float:
	return LEDGER_QUIET_WAIT if action_at(easing_door)=="ledger" else DOOR_EASE_WAIT

func can_wind_bell(at: Vector2i) -> bool:
	var windable := (level==0 and at==LAUNDRY_WINDABLE_BELL) or (level==1 and at==WINDABLE_BELL)
	return windable and dist(player,at)<=1 and action_at(at)=="bell"

func begin_winding_bell(at: Vector2i) -> bool:
	if not end_state.is_empty() or easing_door!=NONE or not can_wind_bell(at):
		return false
	easing_door = at
	easing_left = DOOR_EASE_WAIT
	winding_bell = true
	started = true
	return true

func cancel_easing_door() -> void:
	easing_door = NONE
	easing_left = 0.0
	winding_bell = false

func _ring_bell(at: Vector2i) -> void:
	spent_bells[at] = true
	_hear(at,3.8,true)
	emit_event("bell")

func interact(at: Vector2i) -> bool:
	if not end_state.is_empty() or dist(player,at)>1:
		return false
	cancel_easing_door()
	var kind := action_at(at)
	match kind:
		"listen":
			if at!=player:
				return false
			# Spend only the remaining time until the next patrol move.
			# Real-time waiting and the guard's other rules still work.
			started = true
			tick(maxf(.001,enemy_clock+.0001))
			emit_event("listen")
		"key":
			has_key = true
			emit_event("key")
		"door":
			doors[at] = true
			if dist(enemy,at)<=5 and not forced_sound:
				_hear(at,1.28)
			emit_event("door")
		"shut":
			doors.erase(at)
			emit_event("door_close")
		"bell": _ring_bell(at)
		"power","emergency_power":
			power = true
			var emergency := kind=="emergency_power"
			_hear(at,4.8 if emergency else 2.4,emergency)
			emit_event(kind)
		"ledger":
			ledger_time = LEDGER_WAIT
			if not forced_sound and dist(enemy,at)<=5:
				_hear(at,1.9)
			emit_event("ledger_open")
		"exit":
			ledger_time = 0.0
			if level == 0:
				_load_floor(1)
				return true
			end_state = "escaped"
			emit_event("escaped")
		"room13","leave_wing":
			end_state = "room13" if kind=="room13" else "left"
			emit_event(end_state)
		"locked":
			emit_event("locked")
			return false
		_: return false
	started = true
	_refresh_watch()
	return true

func _hear(at: Vector2i, seconds: float,force := false,source := "sound") -> void:
	# Acquiring sight at the end of the same approach doesn't erase its lead.
	if source!="sight" or at!=heard_target or _lead.is_empty():
		_lead = "lure" if force else source
	heard_target = at
	target_signal = TargetSignal.SIGHT if source=="sight" else (TargetSignal.LURE if force else TargetSignal.NOISE)
	noise_time = seconds
	forced_sound = force

func clear_ray(from: Vector2i,to: Vector2i) -> bool:
	var offset := to-from
	if offset.x != 0 and offset.y != 0:
		return false
	var normal := Vector2i(signi(offset.x),signi(offset.y))
	var cursor := from+normal
	while cursor!=to:
		if not walkable(cursor):
			return false
		cursor += normal
	return true

func _can_see(at: Vector2i) -> bool:
	var distance := dist(enemy,at)
	# A bell is a distraction; the noisy relay attracts but does not blind the watcher.
	if cell(at)=="H" or (forced_sound and cell(heard_target)!="F" and distance>1):
		return false
	return distance<=1 or (distance<=(6 if is_lit(at) else 3) and clear_ray(enemy,at))

# Visibility for the camera, not an alteration to the guard's detection.
func player_sees_watcher() -> bool:
	var steps := maxi(absi(enemy.x-player.x),absi(enemy.y-player.y))
	if dist(enemy,player)>9:
		return false
	var previous := player
	for n in range(1,steps):
		var point := Vector2i(Vector2(player).lerp(Vector2(enemy),float(n)/steps).round())
		if not walkable(point):
			return false
		if point.x!=previous.x and point.y!=previous.y and not walkable(Vector2i(point.x,previous.y)) and not walkable(Vector2i(previous.x,point.y)):
			return false
		previous = point
	if previous.x!=enemy.x and previous.y!=enemy.y and not walkable(Vector2i(enemy.x,previous.y)) and not walkable(Vector2i(previous.x,enemy.y)):
		return false
	return true

func watcher_echo(step: Vector2i) -> Vector2i:
	if dist(player,step)>4 or cell(step)=="C" or step==player:
		return NONE
	var route := path(player,step)
	return route[0] if not route.is_empty() and route.size()<=4 else NONE

func knows_player() -> bool:
	return _can_see(player)

func watched_tiles() -> Array[Vector2i]:
	var watched: Array[Vector2i] = []
	for direction: Vector2i in DIRECTIONS:
		for step in range(1,7):
			var at := enemy+direction*step
			if not walkable(at):
				break
			if _can_see(at):
				watched.append(at)
	return watched

func _refresh_watch() -> void:
	visible_watch = end_state.is_empty() and knows_player()
	if visible_watch:
		_hear(player,1.18,false,"sight")

func tick(delta: float) -> void:
	if not end_state.is_empty():
		return
	if player == enemy and not hiding():
		lose()
		return
	if not started:
		return
	noise_time = maxf(0,noise_time-delta)
	if noise_time<=0:
		heard_target = NONE
		target_signal = TargetSignal.NONE
		_lead = ""
		forced_sound = false
	if armed_bell!=NONE:
		bell_left = maxf(0.0,bell_left-delta)
		if bell_left==0.0:
			_ring_bell(armed_bell)
			armed_bell = NONE
	_refresh_watch()
	enemy_clock -= delta
	if enemy_clock<=0.0:
		_advance_watcher()
	if easing_door!=NONE:
		easing_left -= delta
		var quiet_search := action_at(easing_door)=="ledger"
		var valid := can_wind_bell(easing_door) if winding_bell else (
			dist(player,easing_door)<=1 if quiet_search else (dist(player,easing_door)==1 and action_at(easing_door)=="door"))
		if not end_state.is_empty() or not valid:
			cancel_easing_door()
		elif easing_left<=0.0:
			if winding_bell:
				armed_bell = easing_door
				bell_left = BELL_DELAY
				spent_bells[armed_bell] = true
				emit_event("bell_armed")
			elif quiet_search:
				has_ledger = true
				emit_event("ledger")
			else:
				doors[easing_door] = true
				_refresh_watch()
				emit_event("eased_door")
			cancel_easing_door()
	if ledger_time>0.0 and end_state.is_empty():
		ledger_time = maxf(0.0,ledger_time-delta)
		if ledger_time<=0.0:
			has_ledger = true
			emit_event("ledger")

func _advance_watcher() -> void:
	enemy_clock = .29 if noise_time>0 else .45
	var way: Array = PATROLS[level]
	var target := heard_target
	if target==NONE:
		target = way[patrol_index]
		if enemy == target:
			patrol_index = (patrol_index+1)%way.size()
			target = way[patrol_index]
	var route := path(enemy,target,true)
	if not route.is_empty():
		enemy_facing = route[0]-enemy
		enemy = route[0]
	elif target==way[patrol_index]:
		patrol_index = (patrol_index+1)%way.size()
	if player==enemy and not hiding():
		lose(_lead)
	else:
		_refresh_watch()

func path(from: Vector2i,to: Vector2i,ghost := false) -> Array[Vector2i]:
	var route: Array[Vector2i] = []
	if from==to or not walkable(to,ghost):
		return route
	var queue: Array[Vector2i] = [from]
	var read := 0
	var came := {from:NONE}
	while read<queue.size():
		var at := queue[read]
		read += 1
		if at==to:
			while at!=from:
				route.push_front(at)
				at = came[at]
			return route
		for direction: Vector2i in DIRECTIONS:
			var next: Vector2i = at+direction
			if not came.has(next) and walkable(next,ghost):
				came[next] = at
				queue.append(next)
	return route

func lose(cause := "contact") -> void:
	capture_cause = cause if not cause.is_empty() else "contact"
	cancel_easing_door()
	ledger_time = 0.0
	visible_watch = false
	end_state = "caught"
	emit_event("caught")

func emit_event(key: String) -> void:
	event = key
	serial += 1
