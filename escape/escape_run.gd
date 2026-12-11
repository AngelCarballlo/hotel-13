extends RefCounted

const FLOOR_NAMES := ["LAVANDERÍA","VESTÍBULO"]
# # wall, C quiet carpet, H linen refuge, + swinging door, L pool of light.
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
		"#..+...##...#",
		"#..##M..#...#",
		"#......+#...#",
		"#..L.#......#",
		"#....#..##..#",
		"#.H..#..##..#",
		"#...B+..C...#",
		"#....###....#",
		"#...H.....L.#",
		"#...@.......#",
		"#############",
	],
]
const PATROLS := [
	[Vector2i(9,4),Vector2i(11,5),Vector2i(11,8),Vector2i(8,10),Vector2i(7,6),Vector2i(7,2)],
	[Vector2i(5,8),Vector2i(6,5),Vector2i(4,3),Vector2i(3,8),Vector2i(3,13),Vector2i(7,13)],
]
const DIRECTIONS := [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const NONE := Vector2i(-1,-1)
var level := 0
var player := Vector2i.ZERO
var enemy := Vector2i.ZERO
var facing := Vector2i.DOWN
var enemy_facing := Vector2i.DOWN
var heard_target := NONE
var noise_time := 0.0
var forced_sound := false
var visible_watch := false
var patrol_index := 0
var enemy_clock := 0.0
var has_key := false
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
	noise_time = 0.0
	forced_sound = false
	visible_watch = false
	patrol_index = 0
	enemy_clock = .45
	doors.clear()
	spent_bells.clear()
	started = false
	end_state = ""
	emit_event("floor")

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
	return MAPS[level][at.y][at.x]

func goal() -> Vector2i:
	return marker("D" if level == 0 else "E")

func hiding() -> bool:
	return cell(player) == "H"

func walkable(at: Vector2i, ghost := false) -> bool:
	var tile := cell(at)
	return tile != "#" and (tile != "+" or doors.has(at)) and (not ghost or tile != "H")

func dist(a: Vector2i,b: Vector2i) -> int:
	return absi(a.x-b.x)+absi(a.y-b.y)

func walk(direction: Vector2i) -> bool:
	if not end_state.is_empty() or direction not in DIRECTIONS:
		return false
	facing = direction
	var soon := player+direction
	if not walkable(soon):
		return false
	started = true
	player = soon
	if not hiding() and cell(player) not in ["C"] and not forced_sound and dist(enemy,player)<=4:
		_hear(player,1.08)
	if player == enemy and not hiding():
		lose()
	return true

func is_lit(at: Vector2i) -> bool:
	for lamp: Vector2i in markers("L"):
		if dist(lamp,at)<=2 and (lamp.x==at.x or lamp.y==at.y) and clear_ray(lamp,at):
			return true
	return level==1 and power and at.y<=5

func action_at(at: Vector2i) -> String:
	match cell(at):
		"K": return "" if has_key else "key"
		"+": return "shut" if doors.has(at) else "door"
		"B": return "" if spent_bells.has(at) else "bell"
		"P": return "" if power else "power"
		"D","E": return "exit" if (has_key if level==0 else power) else "locked"
		_: return ""

func nearby() -> Vector2i:
	var candidates: Array[Vector2i] = [player+facing,player]
	for dir in DIRECTIONS:
		if dir!=facing:
			candidates.append(player+dir)
	for at in candidates:
		if not action_at(at).is_empty():
			return at
	return NONE

func interact(at: Vector2i) -> bool:
	if not end_state.is_empty() or dist(player,at)>1:
		return false
	var kind := action_at(at)
	match kind:
		"key":
			has_key = true
			emit_event("key")
		"door":
			doors[at] = true
			if dist(enemy,at)<=5 and not forced_sound:
				_hear(at,1.28)
			emit_event("door")
		"shut":
			if at == player or at == enemy:
				return false
			doors.erase(at)
			emit_event("door")
		"bell":
			spent_bells[at] = true
			_hear(at,3.8,true)
			emit_event("bell")
		"power":
			power = true
			_hear(at,2.4)
			emit_event("power")
		"exit":
			if level == 0:
				_load_floor(1)
				return true
			end_state = "escaped"
			emit_event("escaped")
		"locked":
			emit_event("locked")
			return false
		_: return false
	started = true
	return true

func _hear(at: Vector2i, seconds: float,force := false) -> void:
	heard_target = at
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

func knows_player() -> bool:
	if hiding() or (forced_sound and dist(enemy,player)>1):
		return false
	var d := dist(enemy,player)
	return d<=1 or (d<=(6 if is_lit(player) else 3) and clear_ray(enemy,player))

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
		forced_sound = false
	visible_watch = knows_player()
	if visible_watch:
		_hear(player,1.18)
	enemy_clock -= delta
	if enemy_clock>0:
		return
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
		lose()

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
		for direction in DIRECTIONS:
			var next: Vector2i = at+direction
			if not came.has(next) and walkable(next,ghost):
				came[next] = at
				queue.append(next)
	return route

func lose() -> void:
	end_state = "caught"
	emit_event("caught")

func emit_event(key: String) -> void:
	event = key
	serial += 1
