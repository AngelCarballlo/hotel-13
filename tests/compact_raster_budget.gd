extends SceneTree

func _initialize() -> void:
	var menu := load("res://ui/pause_menu.gd")
	if not menu.has_method("compact_3d_scale"):
		printerr("FAIL: no smooth compact 3D raster budget")
		quit(1)
		return
	for test in [[Vector2(1520,856),0.72,480.0/856.0],
			[Vector2(800,450),0.72,0.72],[Vector2(778,1688),0.72,480.0/778.0],
			[Vector2(1520,856),0.55,0.55],[Vector2.ZERO,0.72,0.72]]:
		if not is_equal_approx(menu.compact_3d_scale(test[0],test[1]),test[2]):
			printerr("FAIL: compact short-edge budget: ",test)
			quit(1)
			return
	print("compact_raster_budget: ok")
	quit()
