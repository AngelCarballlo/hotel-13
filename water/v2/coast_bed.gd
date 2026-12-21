extends RefCounted
## Analytic survey for the surf break, shared by simulation and seabed mesh.
## Metres: +x along the beach, +z landward, y=0 mean water level.

static func height(x: float, z: float) -> float:
	if z >= 0.0:
		var toe := smoothstep(28.0, 49.0, z)
		return z * 0.07 + toe * (1.9 + 1.30*cos(.057*x+.032*z) + .80*sin(.045*x-.075*z) + .45*cos(.132*x-.052*z))
	var d := -z
	# Sandy beach toe, then rising reef slope and deeper outer approach.
	var base := -(0.22*d - 1.2*(1.0-exp(-d/8.0)) + 0.06*maxf(0.0,d-55.0))
	var crest := 32.0 + 6.0*sin(0.024*x)
	var span := (d-crest)/8.5
	var bank := (2.15 + 0.62*sin(0.032*x))*exp(-span*span)*smoothstep(12.0,20.0,d)
	return base + bank

static func profile(x: float, start_z: float, cell_size: float, count: int) -> PackedFloat64Array:
	var cells := PackedFloat64Array()
	cells.resize(count)
	for i in count:
		cells[i] = height(x, start_z + float(i)*cell_size)
	return cells
