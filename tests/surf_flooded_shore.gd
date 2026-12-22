extends SceneTree
# Fixed water column, flat bed: exercise controller transitions without setting
# a private state or using render/shell height to decide whether ground is dry.
const Rider := preload("res://rider/surf_controller.gd")
const DT := 1.0/60.0

class Shore:
	var depth := 0.30
	func sample_height(_x:float, _z:float, _t:float) -> float: return depth
	func sample_normal(_x:float, _z:float, _t:float) -> Vector3: return Vector3.UP
	func sample_velocity(_x:float, _z:float, _t:float) -> Vector3: return Vector3.ZERO
	func wave_energy(_x:float, _z:float, _t:float) -> float: return 0.0
	func tube_amount(_p:Vector3, _t:float) -> float: return 0.0
	func layers(_p:Vector3, _t:float) -> Array[Dictionary]:
		if depth<=0.0: return []
		return [{"bottom_y":0.0,"top_y":depth,"normal":Vector3.UP,"velocity":Vector3.ZERO,"is_bulk":true}]

func _initialize() -> void: call_deferred("run")

func make(shore:Shore, physical:=true) -> Node3D:
	var r := Rider.new()
	r.set_wave_field(shore)
	r.set_ground_height(func(_x:float,_z:float) -> float: return 0.0)
	r.haptics_enabled=false
	if physical: r.enable_physical_water(shore.layers)
	root.add_child(r)
	return r

func run() -> void:
	var shore := Shore.new()
	var walker = make(shore)
	walker.return_to_beach(Vector3(0,0,.60))
	walker.advance(DT,DT)
	var wade: bool = walker.state==&"walk" and is_zero_approx(walker.position.y)
	walker.free()
	shore.depth=1.65
	var rider = make(shore)
	rider.place_on_board(Vector3(0,0,.24),Vector3.BACK,4.0,0.0)
	var y_before:float=rider.position.y
	rider.advance(DT,DT)
	var rides: bool = rider.position.z>.25 and rider.state==&"surf" and absf(rider.position.y-y_before)<.05
	shore.depth=.19
	rider.advance(DT,DT*2.0)
	var drains: bool = rider.state==&"walk" and is_zero_approx(rider.position.y)
	rider.free()

	shore.depth=1.65
	var legacy = make(shore,false)
	legacy.place_on_board(Vector3(0,0,.24),Vector3.BACK,4.0,0.0)
	legacy.advance(DT,DT)
	var legacy_same: bool = legacy.state==&"walk"
	legacy.free()
	print("flooded shore: knee-deep wade=%s, drainage returns on foot=%s, board does not snap to deep bed=%s, legacy unchanged=%s" % [wade,drains,rides,legacy_same])
	quit(0 if wade and drains and rides and legacy_same else 1)
