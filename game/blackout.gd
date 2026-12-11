extends RefCounted
## A self-contained rescue run. Personal bests for the classic hotel shifts are not altered.

const INCIDENTS := [
	{"sprite":3,"name":"Nora Soler","line":"El pasillo se apagó tras de mí.","signal":"live","real":true,
	 "detail":"La figura y su reflejo se mueven a la vez."},
	{"sprite":1,"name":"Mara Bell","line":"Abre. Ya te sé el nombre.","signal":"hand","real":false,
	 "detail":"El espejo muestra una mano alzada. Mara no se ha movido."},
	{"sprite":5,"name":"Leo Rivas","line":"Soy del cuarto 05. No veo nada.","signal":"dark","real":true,
	 "detail":"El circuito de su espejo no responde."},
	{"sprite":6,"name":"Eva Gil","line":"Hay algo detrás del cuarto 04.","signal":"live","real":true,
	 "detail":"La figura y su reflejo se mueven a la vez."},
	{"sprite":2,"name":"Tomás Ríos","line":"Soy yo. No gastes la batería.","signal":"dark","real":false,
	 "detail":"El circuito de su espejo no responde."},
	{"sprite":4,"name":"Irma Soto","line":"¿Por qué me dejas aquí fuera?","signal":"empty","real":false,
	 "detail":"El espejo funciona. Dentro no refleja a nadie."},
	{"sprite":7,"name":"Simón Luna","line":"Está subiendo. No me dejes aquí.","signal":"dark","real":true,
	 "detail":"El circuito de su espejo no responde."},
	{"sprite":0,"name":"Elena Vidal","line":"He cerrado la puerta del sótano.","signal":"live","real":true,
	 "detail":"La figura y su reflejo se mueven a la vez."},
]
const MAX_BREACHES := 2
const RESCUE_GOAL := 4

const DARK_LINES := [
	"La puerta se quedó a medias.",
	"¿Hay alguien en recepción?",
	"No puedo ver la salida.",
]

var incidents: Array = INCIDENTS.duplicate(true)
var index := 0
var charges := 2
var escape_open := true
var breaches := 0
var rescued := 0
var certified := false
var submitted := false
var verdict := ""

func current() -> Dictionary:
	return incidents[index].duplicate() if index < incidents.size() else {}

func previous_line() -> String:
	return str(incidents[index-1].line) if index > 0 else ""

func prepare_replay(seed: int) -> void:
	if index != 0 or submitted or charges != 2:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	incidents = INCIDENTS.duplicate(true)
	var impostor := rng.randi_range(0,2)
	for i in range(3):
		incidents[[2,4,6][i]].real = i != impostor
		incidents[[2,4,6][i]].line = DARK_LINES[i]
	var echo_sprite: int = incidents[1 if rng.randi_range(0,1)==0 else 5].sprite
	# Keep the first mirror demonstration and rearrange everyone afterwards.
	for tail in range(incidents.size()-1,1,-1):
		var other := rng.randi_range(1,tail)
		var case: Dictionary = incidents[tail]
		incidents[tail] = incidents[other]
		incidents[other] = case
	for i in range(1,incidents.size()):
		if incidents[i].sprite == echo_sprite:
			incidents[i].signal = "dark"
			incidents[i].detail = "El circuito de su espejo no responde."
			incidents[i].line = incidents[i-1].line
			break

func finished() -> bool:
	return breaches >= MAX_BREACHES or index >= incidents.size()

func can_verify() -> bool:
	return not finished() and not submitted and not certified and charges > 0 and current().signal == "dark"

func verify() -> bool:
	if not can_verify():
		return false
	charges -= 1
	certified = true
	return true

func decide(action: String) -> bool:
	if not action in ["open","deny","stairs"] or finished() or submitted or (action == "stairs" and not escape_open):
		return false
	submitted = true
	var human: bool = current().real
	match action:
		"open":
			if human:
				rescued += 1
				verdict = "Ya está dentro. Corre hacia recepción."
			else:
				breaches += 1
				verdict = "La figura cruzó y las luces del vestíbulo se apagaron." if breaches == 1 else "El cierre ha cedido. Ya están dentro."
		"deny":
			verdict = "Los golpes se alejan por el hueco."
			if human:
				verdict = "La voz se quedó del otro lado. No cuenta como rescate."
		"stairs":
			escape_open = false
			verdict = "La esclusa cerró antes de que la figura tocara la puerta interior."
			if human:
				rescued += 1
				verdict = "Ha llegado a la calle. La escalera se bloquea después de usarla."
	return true

func advance() -> void:
	if not submitted:
		return
	index += 1
	submitted = false
	certified = false

func ending() -> String:
	if breaches >= MAX_BREACHES:
		return "breach"
	if rescued < RESCUE_GOAL:
		return "stranded"
	return "clean" if breaches == 0 and rescued == 5 else "survived"
