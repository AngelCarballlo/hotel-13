extends SceneTree
# Measure the real connected strip: an overhead opening, an undercut before
# immersion, and a crown fed by the swell rather than a second hump on top.
const Swell := preload("res://water/v2/plunging_wave.gd")
const Sheet := preload("res://water/v2/breaker.gd")
var wave := Swell.new()
var clock := 0.0
func sea(x:float,z:float) -> float:
	return wave.face(x,z,clock,.0,.0).x
func _initialize()->void:
	var b:=Sheet.new()
	b.plunge=wave
	b.configure(func(x,z):return Vector4(sea(x,z),0,12,-12),Callable(),-36.,21.,1.)
	b.set_surface_sampler(sea)
	b.set_bed_sampler(func(_x,_z):return -12.)
	var worst_crown:=0.0
	var hook:=0.
	var wet_gap:=0.
	var open_sections:=0
	var longest_throw:=0.
	for k in range(35*30,42*30):
		clock=k/30.
		b.advance(1./30.,clock)
		for s in b._sections:
			if s.strength<.68 or absf(s.x)>9 or wave.packet_id(s.x,clock)!=3:continue
			var foremost:float=s.z
			var gap:=0.
			var bite:=0.
			for i in range(6,b.STRIDE):
				var v:Vector3=s.inner[i]
				var above:float=v.y-sea(s.x,v.z)
				if above<.30:continue
				foremost=maxf(foremost,v.z)
				bite=maxf(bite,foremost-v.z)
				gap=maxf(gap,above)
				worst_crown=maxf(worst_crown,v.y-s.y)
			if bite>.2 and gap>3.:open_sections+=1
			hook=maxf(hook,bite);wet_gap=maxf(wet_gap,gap);longest_throw=maxf(longest_throw,foremost-s.z)
	b.free()
	print("GIANT CUFF: open sections ",open_sections,", free edge undercut ",hook,", cavity ",wet_gap,", crown rise above swell ",worst_crown,", throw ",longest_throw)
	quit(0 if open_sections>=12 and hook>=1.8 and worst_crown<=4.2 and longest_throw>=23. else 1)
