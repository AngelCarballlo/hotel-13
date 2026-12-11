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

var index := 0
var charges := 2
var escape_open := true
var breaches := 0
var rescued := 0
var certified := false
var submitted := false
var verdict := ""

func current() -> Dictionary:
	return INCIDENTS[index] if index < INCIDENTS.size() else {}

func finished() -> bool:
	return breaches >= MAX_BREACHES or index >= INCIDENTS.size()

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
