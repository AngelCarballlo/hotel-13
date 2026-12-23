extends "res://presentation/chase_camera.gd"
## Show the open shoulder obliquely; a directly rear-facing shoreline camera
## flattens an approaching wave into an edge-to-edge horizontal wall.
func _composition(target:Vector3, forward:Vector3, velocity:Vector3, state:StringName, speed:float)->Array:
	var frame := super._composition(target,forward,velocity,state,speed)
	var right := forward.cross(Vector3.UP)
	var eye:Vector3 = frame[0]
	var aim:Vector3 = frame[1]
	if state==&"walk" or state==&"swim":
		eye += (right*4.4-forward*3.2+Vector3.UP*1.9)*_zoom
		aim += right*.35+Vector3.UP*.9
	elif state==&"surf" or state==&"air":
		var cross_shore:=1.0-smoothstep(.15,.80,absf(forward.x))
		# During take-off move off axis. Once on a rail, stay shore-side
		# instead of putting the breaking crest between the player and lens.
		var side:Vector3=right*(5.2*cross_shore)+Vector3.BACK*(2.5*(1.-cross_shore))
		eye += (side-forward*2.8+Vector3.UP*(.35+.65*cross_shore))*_zoom*(1.-.7*_tube)
		aim += side*.12+Vector3.UP*1.15
	frame[0]=eye;frame[1]=aim
	return frame

func steering_heading() -> Vector3:
	# Looking sideways at a swell must not rotate a held outward paddle stroke.
	return Vector3(-sin(_yaw),0.,-cos(_yaw))

func _point_at_focus(max_turn:float=INF, look_allowance:float=.16) -> void:
	# A passing lip temporarily retracts the boom. In that close shot the
	# frame is for the rider *and deck*, not just the head and the wave.
	var standing_anchor := _body
	var near_rider := (1.-smoothstep(2.8,6.2,global_position.distance_to(_body))) if _has_body else 0.
	_body.y -= .60*near_rider
	super._point_at_focus(max_turn,lerpf(look_allowance,.025,near_rider))
	_body = standing_anchor
