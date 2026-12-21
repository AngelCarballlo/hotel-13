extends SceneTree
# A collapsed back-to-front chord cuts straight through the convex face.
# Sample the actual render/collision strip, not a reconstruction diagram.
const Swell := preload("res://water/v2/plunging_wave.gd")
const Sheet := preload("res://water/v2/breaker.gd")
var wave := Swell.new()
var clock := 0.0

func sea(x:float,z:float) -> float:
	return wave.face(x,z,clock,.0,.0).x

func _initialize() -> void:
	var b := Sheet.new()
	b.plunge=wave
	b.configure(func(x,z):return Vector4(sea(x,z),0,8,-8),Callable(),-18,18,1.)
	b.set_surface_sampler(sea)
	b.set_bed_sampler(func(_x,_z):return -8.)
	var longest := 0.0
	var tested := 0
	var hook := 0.0
	for k in range(60,79):
		clock=k/6.0
		b.advance(1./30.,clock)
		for s in b._sections:
			if s.strength<.68:continue
			for i in range(1,7):
				longest=maxf(longest,s.inner[i].distance_to(s.inner[i-1]))
			# After the outermost turn, does the airborne free edge
			# return into the tube before it enters the receiving face?
			var foremost := -INF
			for i in range(b.PARTS/2,b.STRIDE):
				var point:Vector3=s.inner[i]
				foremost=maxf(foremost,point.z)
				if point.y>sea(s.x,point.z)+.28:hook=maxf(hook,foremost-point.z)
			tested+=1
	b.free()
	print("Longest heel segment: %.3f m (%d loaded sections)"%[longest,tested])
	print("Free lip turns back %.3f m before immersion"%hook)
	quit(0 if tested>50 and longest<1.10 and hook>.18 else 1)
