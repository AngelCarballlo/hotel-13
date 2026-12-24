extends RefCounted
## Repeatable starts on the actual swell train. The chosen phase belongs to
## the simulation clock, so the lip, wet surface, view and board all agree.
const Field := preload("res://water/v3/wave_field.gd")

static func entry(field: Field, kind: StringName, side: int) -> Dictionary:
	if side != 1 and side != -1: return {}
	if kind == &"ramp":
		# Approach the open shoulder from the trough, clear of the pitching lip.
		return {"point": Vector3(25., 0., -91.), "direction": Vector3.FORWARD,
			"speed": 11., "time": 0., "guide": false}
	if kind != &"tube" and kind != &"giant": return {}
	var giant := kind == &"giant"
	var packet := -3 if giant else 0
	var x := 6. * sin(2.15 * packet) + side * 2.5
	var crest_z := -53.
	# All crests have the same phase speed. Solve the epoch at this X
	# instead of teleporting to a fixed height or extrapolating the last wave.
	var time := (crest_z - field._crest(x, 0., packet).x) / Field.SPEED
	var line := field.ride_line(x, crest_z, time)
	if not line.is_finite(): return {}
	var point := Vector3(x, field.sample_height(x, line.x, time), line.x)
	var chest := point + Vector3.UP * .85
	if field.tube_amount(chest, time) < .25 or field.shell_contact(chest, time, .15):
		return {}
	# Velocity tangent to a moving contour, dz/dt = local phase + slope * dx/dt.
	var along := float(side) * (10. if giant else 8.)
	var velocity := Vector3(along, 0., line.z + along * line.y)
	return {"point": point, "direction": velocity.normalized(),
		"speed": velocity.length(), "time": time, "guide": true}
