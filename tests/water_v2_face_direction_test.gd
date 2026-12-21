extends SceneTree

const Field := preload("res://water/v2/navigable_field.gd")

func _initialize() -> void:
	var f := Field.new()
	var front := 0.0
	var back := 0.0
	if not f.reset():
		quit(2)
		return
	for i in 750:
		if not f.advance(1.0/60.0):
			quit(2)
			return
		if i<420 or i%12!=0:
			continue
		for z in range(-48,-14):
			var n := f.sample_normal(0.0,z,f.time())
			var e := f.wave_energy(0.0,z,f.time())
			if n.z > 0.15:
				front = maxf(front,e)
			elif n.z < -0.15:
				back = maxf(back,e)
	print("face along flow: %.3f; offshore backslope: %.3f" % [front,back])
	quit(0 if front > back+0.20 else 1)
