extends SceneTree
# Contact shading under a thick lip must travel with the real hollow, not with
# a camera vignette. Validate both columns consumed by the GPU.
const W := preload("res://ocean/wave_field.gd")
const S := preload("res://water/ocean_surface.gd")
func _initialize()->void:
	call_deferred("_run")
func _run()->void:
	var sea:=S.new()
	root.add_child(sea)
	sea.set_field(W)
	sea.set_rider(Vector3(0,0,-29),5,true)
	if not ("_roof_image" in sea):
		printerr("FAIL water: base has no physical hollow-contact data")
		sea.free();quit(1);return
	var failed:=false
	for t in [.0,.13,.29,5.08,.111]:
		sea.apply_time(t)
		for f in 2:
			var sample_t:float=(sea._frame+f)*sea.SNAPSHOT_DT
			for i in range(10,sea._xs.size()-10,3):
				var s=W.break_section(sea._anchor.x+sea._xs[i],sample_t)
				var c:Color=sea._roof_image.get_pixel(i,f)
				failed=failed or absf(c.r-s.crest)>.002 or absf(c.g-s.rx)>.002
				failed=failed or absf(c.b-s.power*(1.0-s.collapse))>.001
	sea.free()
	if failed:
		printerr("FAIL water: optical shadow doesn't agree with physical curtain")
	else:
		print("PASS water: actual roof columns, moving clock, open/closed cavity")
	quit(1 if failed else 0)
