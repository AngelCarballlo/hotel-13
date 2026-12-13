extends RefCounted

const CLOCK := ["03:15","03:16","03:17","03:18"]
var position := 0
var beat := 0
var alert := 0
var opened := false
var finished := false
var notice := ""

func clock() -> String:
	return CLOCK[beat]

func motor_running() -> bool:
	return beat==2

func _advance() -> void:
	beat = (beat+1)%CLOCK.size()
	alert = maxi(0,alert-1)

func wait() -> void:
	if not finished:
		_advance()
		notice = ""

func pull() -> void:
	if position!=1 or opened:
		return
	var masked := motor_running()
	opened = true
	_advance()
	alert = 0 if masked else 2
	notice = "El motor tapa el golpe." if masked else "El golpe atrae al vigilante."

func step(direction: int) -> void:
	var next := position+direction
	if finished or absi(direction)!=1 or next<0 or next>5:
		return
	if next==2 and position==1:
		if not opened:
			notice = "La verja está cerrada."
			return
		if alert>0:
			_advance()
			notice = "El vigilante corta el paso. Retrocedes."
			return
	position = next
	_advance()
	notice = ""
	finished = position==5
