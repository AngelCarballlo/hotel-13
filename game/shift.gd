extends RefCounted

const GUESTS := [
	{"name":"Elena Vidal", "room":6, "claim":6, "party":1, "shadows":1, "knocks":2, "heard":2, "hand":false},
	{"name":"Mara Bell", "room":13, "claim":13, "party":1, "shadows":1, "knocks":2, "heard":2, "hand":true},
	{"name":"Tomás Ríos", "room":8, "claim":9, "party":1, "shadows":1, "knocks":2, "heard":2, "hand":false},
	{"name":"Nora Soler", "room":12, "claim":12, "party":1, "shadows":1, "knocks":3, "heard":3, "hand":false},
	{"name":"Irma Soto", "room":3, "claim":3, "party":1, "shadows":0, "knocks":2, "heard":2, "hand":false},
	{"name":"Leo Rivas", "room":5, "claim":5, "party":1, "shadows":1, "knocks":2, "heard":3, "hand":false},
	{"name":"Eva Gil", "room":4, "claim":4, "party":1, "shadows":1, "knocks":1, "heard":1, "hand":false},
	{"name":"Simón Luna", "room":7, "claim":7, "party":1, "shadows":1, "knocks":3, "heard":3, "hand":false},
]


const PROTOCOLS := [
	{"name":"Recepción", "difficulty":"Inicial", "time":120,
	 "brief":"Coteja habitación, figuras y golpes con la reserva."},
	{"name":"Relevo", "difficulty":"Intermedio", "time":115,
	 "brief":"Solo los cambios firmados sustituyen la habitación de la reserva."},
	{"name":"Medianoche", "difficulty":"Experto", "time":110,
	 "brief":"A partir de las 00:00, usa el código nuevo que indica el parte."},
]
# Each layer is a separate arrivals file for the same eight sprite identities.
const AMENDMENTS := [
	[],
	[
		{"claim":9,"move":9,"signed":true},
		{"claim":13,"move":11,"signed":false,"hand":false},
		{"room":6,"claim":9,"move":9,"signed":false},
		{"claim":12,"move":10,"signed":true},
		{"shadows":1},
		{"heard":2,"hand":true},
		{"heard":2},
		{"claim":11,"move":11,"signed":true},
	],
	[
		{"arrival":-1,"rotation":3},
		{"arrival":0,"rotation":3,"heard":3,"hand":false},
		{"arrival":1,"rotation":3,"claim":8},
		{"arrival":2,"rotation":2,"heard":3},
		{"arrival":3,"rotation":1,"heard":1,"shadows":1,"claim":9,"move":9,"signed":true},
		{"arrival":6,"rotation":3},
		{"arrival":7,"rotation":2,"heard":1},
		{"arrival":9,"rotation":2,"heard":2,"hand":true},
	],
]

var index := 0
var score := 0
var results: Array[Dictionary] = []
var submitted := false
var protocol := 0
var roster := [0,1,2,3,4,5,6,7]

func start() -> void:
	roster = [0,1,2,3,4,5,6,7]
	index = 0
	score = 0
	results.clear()
	submitted = false

func select_shift(which: int) -> bool:
	if which < 0 or which >= PROTOCOLS.size():
		return false
	protocol = which
	start()
	return true

func seed_roster(seed: int) -> void:
	# Keep the examples first, and keep the midnight queue chronological.
	if not seed or protocol == 2 or index != 0 or submitted:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for tail in range(roster.size()-1,2,-1):
		var other := rng.randi_range(2,tail)
		var swap: int = roster[tail]
		roster[tail] = roster[other]
		roster[other] = swap

func case_count() -> int:
	return GUESTS.size()

func practice_limit(practice: bool) -> int:
	return 0 if practice else PROTOCOLS[protocol].time

func current() -> Dictionary:
	if finished():
		return {}
	var sprite: int = roster[index]
	var g: Dictionary = GUESTS[sprite].duplicate()
	g.merge({"move":0,"signed":false,"arrival":-1,"rotation":0,"sprite":sprite})
	if protocol:
		g.merge(AMENDMENTS[protocol][sprite],true)
	return g

func paper_room() -> int:
	var g := current()
	return int(g.move if g.signed else g.room)

func paper_knocks() -> int:
	var g := current()
	return int(g.rotation if protocol == 2 and g.arrival >= 0 and g.rotation else g.knocks)

func finished() -> bool:
	return index >= case_count()

func decide(admit: bool) -> Dictionary:
	if finished() or submitted:
		return {}
	var g := current()
	var correct_room := paper_room()
	var correct_code := paper_knocks()
	var clear: bool = not g.hand and g.shadows == g.party and g.claim == correct_room and g.heard == correct_code
	var reason := "La reserva, el espejo y los golpes coincidían."
	if g.hand:
		reason = "En el espejo apareció una mano que no era suya."
	elif g.shadows != g.party:
		reason = "La cabina no reflejaba a la persona que tenías delante."
	elif g.claim != correct_room:
		if g.signed:
			reason = "El cambio firmado manda: la reserva pasó a la %02d." % correct_room
		elif g.move:
			reason = "El cambio sin firma no vale. Le correspondía la %02d." % correct_room
		else:
			reason = "Pidió la habitación %02d, pero tenía reservada la %02d." % [g.claim, correct_room]
	elif g.heard != correct_code:
		if g.rotation:
			var code := "El nuevo código" if g.arrival >= 0 else "Antes de medianoche, el código"
			reason = "%s pedía %s; oíste %d." % [code, _knock_count(correct_code),g.heard]
		else:
			reason = "Oíste %s; la reserva indicaba %d." % [_knock_count(g.heard),correct_code]
	elif g.signed:
		reason = "El cambio a la %02d está firmado y las demás pistas coinciden." % correct_room
	elif g.rotation and g.arrival >= 0:
		reason = "La llamada (%s) encaja con el código que acaba de entrar en vigor." % _knock_count(correct_code)
	var correct: bool = admit == clear
	var result := {"name":g.name,"correct":correct,"admit":admit,"expected_admit":clear,"reason":reason}
	score += int(correct)
	submitted = true
	results.append(result)
	return result

func _knock_count(n: int) -> String:
	return "%d golpe%s" % [n,"" if n == 1 else "s"]

func advance() -> bool:
	if not submitted or finished():
		return false
	index += 1
	submitted = false
	return true

func expire() -> void:
	index = case_count()
	submitted = false
