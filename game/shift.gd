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

var index := 0
var score := 0
var results: Array[Dictionary] = []
var submitted := false

func start() -> void:
	index = 0
	score = 0
	results.clear()
	submitted = false

func current() -> Dictionary:
	return {} if finished() else GUESTS[index]

func finished() -> bool:
	return index >= GUESTS.size()

func decide(admit: bool) -> Dictionary:
	if finished() or submitted:
		return {}
	var g := current()
	var reason := "La reserva, el espejo y los golpes coincidían."
	if g.hand:
		reason = "En el espejo apareció una mano que no era suya."
	elif g.shadows != g.party:
		reason = "La cabina no reflejaba a la persona que tenías delante."
	elif g.claim != g.room:
		reason = "Pidió la habitación %02d, pero tenía reservada la %02d." % [g.claim, g.room]
	elif g.heard != g.knocks:
		reason = "Oíste %d golpes; la reserva indicaba %d." % [g.heard, g.knocks]
	var clear: bool = not g.hand and g.shadows == g.party and g.claim == g.room and g.heard == g.knocks
	var correct: bool = admit == clear
	var result := {"name": g.name, "correct": correct, "admit": admit, "reason": reason}
	score += int(correct)
	submitted = true
	results.append(result)
	return result

func advance() -> bool:
	if not submitted or finished():
		return false
	index += 1
	submitted = false
	return true

func expire() -> void:
	index = GUESTS.size()
	submitted = false
