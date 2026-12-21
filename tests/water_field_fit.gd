extends SceneTree
# Continuously sampled board positions vs the exact two triangles rendered by
# each ocean cell. This catches octave/time/LOD drift hidden by vertex-only tests.
const W := preload("res://ocean/wave_field.gd")
const S := preload("res://water/ocean_surface.gd")
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var sea := S.new()
	root.add_child(sea)
	sea.set_field(W)
	var worst := 0.0
	var sum_sq := 0.0
	var count := 0
	var strongest_foam := 0.0
	for condition in [Vector2(0.55,0),Vector2(.15,73),Vector2(.98,404)]:
		W.configure(condition.x,int(condition.y))
		sea.set_field(W)
		for anchor in [Vector2(0,-29),Vector2(-20,-40),Vector2(33,-64)]:
			sea.set_rider(Vector3(anchor.x,0,anchor.y),4,true)
			for t in [0.03,.095,3.54,10.77]:
				sea.apply_time(t)
				var mat := sea._deep
				var weight: float = mat.get_shader_parameter("frame_blend")
				var nodes := sea._height_image
				var base := sea._anchor
				for iz in range(1,sea._zs.size()-1):
					for ix in range(1,sea._xs.size()-1):
						var x := base.x+sea._xs[ix]
						var z := base.y+sea._zs[iz]
						if absf(x-anchor.x)>8.0 or absf(z-anchor.y)>8.0:
							continue
						var dx:=sea._xs[ix+1]-sea._xs[ix]
						var dz:=sea._zs[iz+1]-sea._zs[iz]
						var c00:=nodes.get_pixel(ix,iz)
						var c10:=nodes.get_pixel(ix+1,iz)
						var c01:=nodes.get_pixel(ix,iz+1)
						var c11:=nodes.get_pixel(ix+1,iz+1)
						strongest_foam=maxf(strongest_foam,lerpf(c00.b,c00.a,weight))
						for f in [Vector2(.23,.32),Vector2(.42,.58),Vector2(.78,.68)]:
							var tri:Color
							if f.x+f.y <= 1:
								tri=c00*(1.0-f.x-f.y)+c10*f.x+c01*f.y
							else:
								tri=c11*(f.x+f.y-1.0)+c10*(1.0-f.y)+c01*(1.0-f.x)
							var h := lerpf(tri.r,tri.g,weight)
							var err := absf(h-W.sample_height(x+f.x*dx,z+f.y*dz,t))
							worst=maxf(worst,err)
							sum_sq+=err*err
							count+=1
	sea.free()
	var rms := sqrt(sum_sq/maxi(1,count))
	print("WATER FIT: ",count," positions near board; max ",snappedf(worst,.0001)," m, RMS ",snappedf(rms,.0001)," m; max physical foam mask ",snappedf(strongest_foam,.001))
	if count<3000 or worst>.14 or rms>.035 or strongest_foam<.65:
		printerr("FAIL: visible ocean drifted from buoyancy, or breaking lips cannot generate foam")
		quit(1)
	else:
		print("PASS water field fit")
		quit(0)
