extends RefCounted

const CLOCK := ["03:15","03:16","03:17","03:18"]
var position := 0
var beat := 0
var alert := 0
var opened := false
var finished := false
var flap_open := false
var evidence := 0
var notice := ""

func clock() -> String:
	return CLOCK[beat]

func motor_running() -> bool:
	return not finished and beat==2

func _advance() -> void:
	beat = (beat+1)%CLOCK.size()
	alert = maxi(0,alert-1)

func wait() -> void:
	if finished:
		if flap_open:
			if alert>0:
				alert -= 1
				notice = "El vigilante se aleja." if alert==0 else "Sigue junto al vagón."
		elif evidence==0:
			evidence = 1
			notice = "El calco dice Muelle Norte."
	else:
		_advance()
		notice = ""

func pull() -> void:
	if finished:
		if evidence==2:
			return
		if not flap_open:
			flap_open = true
			alert = 2
			notice = "El golpe atrae al vigilante."
		elif alert>0:
			flap_open = false
			alert = 0
			notice = "El vigilante cierra la ventanilla."
		else:
			evidence = 2
			notice = "Firma: A. Lago."
		return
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
			notice = "El vigilante corta el paso."
			return
	position = next
	_advance()
	notice = ""
	finished = position==5
