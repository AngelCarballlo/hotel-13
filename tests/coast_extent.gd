extends SceneTree
# Standalone coverage regression: Godot --headless -s res://tests/coast_extent.gd
var failed:=0
func check(ok:bool,what:String) -> void:
	if not ok:
		failed+=1
		printerr("FAIL: ",what)
func _initialize(): call_deferred("_test")
func _test():
	var coast=load("res://coast/coast.gd").new()
	root.add_child(coast)
	var sand:MeshInstance3D=coast.get_node("SandAndSeabed")
	for site in [Vector2(0,6), Vector2(498,8),Vector2(-1061,172),Vector2(62,536),Vector2(2400,6020),Vector2(0,6)]:
		var p:=Vector3(site.x,coast.sample_ground(site.x,site.y),site.y)
		coast.track_rider(p,Vector3.ZERO,&"walk")
		var box:=sand.custom_aabb if sand.custom_aabb.has_volume() else sand.get_aabb()
		var actual:AABB=sand.global_transform*box
		check(actual.has_point(p+Vector3(65.,0.,48.)) and actual.has_point(p-Vector3(65.,0.,48.)),"rendered sand must surround walker with margin at %s"%site)
		if site.y<=16.: check(is_equal_approx(p.y,site.y*.07),"unchanged walk height")
	# Small movements either side of an edge must not thrash the same mesh.
	coast.track_rider(Vector3(222,0,178),Vector3.ZERO,&"walk")
	var center:=sand.position
	var resource:=sand.mesh
	for i in 12:
		coast.track_rider(Vector3(222.+float(i%2)*4.,0,178.+float(i%2)*3.),Vector3.ZERO,&"walk")
		check(sand.position==center and sand.mesh==resource,"no per-tick geometry churn")
	coast.queue_free()
	await process_frame
	print("coast extent: ","PASS" if failed==0 else "FAIL")
	quit(0 if failed==0 else 1)
