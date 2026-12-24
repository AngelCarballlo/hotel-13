extends SceneTree
# Physical wave profile, not a visual-only approximation of the crest.
const Field := preload("res://water/v3/wave_field.gd")

func _initialize() -> void:
	var field := Field.new()
	var lowest := 0.
	var seam_delta := 0.
	var seam_normal := 0.
	var formed := 0
	var unborn := 0
	# Cover a full set, including large waves and both reef shoulders.
	for tick in 96:
		var t := tick*.5
		for x in range(-130,131,5):
			var id := field._id(x,-30.,t)
			var geo := field._reef(x).x
			for i:int in [-1,0,1]:
				var k: int = id+i
				var ca := field._crest(x,t,k)
				for d in range(0,23):
					if ca.x+d < 0.:
						lowest = minf(lowest,field.sample_height(x,ca.x+d,t))
				# Check the actual rounded nearest-packet switch, not the peak.
				var seam: float = Field.FIRST+Field.SPEED*t+(k+.5)*Field.PERIOD-.52*(sqrt(geo*geo+49.)-7.)+.26*geo-field._refract(geo)
				seam_delta = maxf(seam_delta,absf(field.sample_height(x,seam-.002,t)-field.sample_height(x,seam+.002,t)))
				seam_normal = maxf(seam_normal,field.sample_normal(x,seam-.002,t).distance_to(field.sample_normal(x,seam+.002,t)))
			var crest_id := field._id(0.,Field.REEF,t)
			var ca := field._crest(x,t,crest_id)
			var life := field._lip_life(x,crest_id,ca.x)
			var reach := field._pitch(x,crest_id,ca.x)
			if life<.30 or reach<.25 or reach>.60:
				continue
			var toe := field._throw(x,crest_id,ca.y,life)
			var root_y := field.sample_height(x,ca.x,t)
			var endp := field._ocean(x,ca.x+toe,t)
			var visible := field._lip_vertex(x,reach*.75,ca,life,root_y,endp,toe)
			if visible.y-field.sample_height(x,visible.z,t)<.30:
				continue
			if not field.shell_contact(visible,t,.045):
				return _fail("The formed lip is missing its collision")
			formed+=1
			var future := field._lip_vertex(x,.80,ca,life,root_y,endp,toe)
			if future.y-field.sample_height(x,future.z,t)<.35: continue
			# Select a section on the other side of the still-growing tongue,
			# never a point that is also within reach of its actual leading edge.
			var separation:=INF
			for u in 25:
				var rendered := field._lip_vertex(x,reach*u/24.,ca,life,root_y,endp,toe)
				separation=minf(separation,future.distance_to(rendered))
			if separation<.55:continue
			if field.shell_contact(future,t,.045):
				return _fail("Collision with a sheet that has not formed yet")
			unborn+=1
	if lowest < -3.8:
		return _fail("Excessive depression in front of a wave: %.2f m" % lowest)
	if seam_delta>.002 or seam_normal>.005:
		return _fail("A discontinuity at a packet seam: %.5f m / %.5f" % [seam_delta,seam_normal])
	if formed<20 or unborn<10:
		return _fail("Insufficient sampled developing crests")
	print("analytic_wave_shape: trough %.2fm, seam %.4fm and %.4f normal, %d formed/%d unborn lip checks" % [lowest,seam_delta,seam_normal,formed,unborn])
	quit(0)

func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
