extends SceneTree
# Original art must stay usable in the small WebGL build as well as native.
const Visual := preload("res://presentation/surfer_visual.gd")
var failures := PackedStringArray()

func check(ok:bool, message:String) -> void:
	if not ok: failures.append(message)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var model := Visual.new()
	root.add_child(model)
	var skel:Skeleton3D = model.find_child("Skeleton3D",true,false)
	var meshes := model.find_children("*","MeshInstance3D",true,false)
	check(meshes.size()==2,"Only the rider and board should be submitted as individual meshes")
	for node in meshes:
		var mesh:Mesh = node.mesh
		check(mesh.get_surface_count()==1,"Detail must not multiply material draws")
		var arr := mesh.surface_get_arrays(0)
		var rider := (node as MeshInstance3D).skin != null
		check(arr[Mesh.ARRAY_VERTEX].size()<=(9700 if rider else 2000),"Vertex budget exceeded")
		check(arr[Mesh.ARRAY_INDEX].size()/3<=(13000 if rider else 1800),"Triangle budget exceeded")

	for frame in 120:
		model.apply_pose(1./60.,&"surf",Vector3(0,0,-6),.2,Vector3.UP,.25)
	if skel:
		var front := position_of(skel,"FootL"); var rear := position_of(skel,"FootR")
		check(front.distance_to(Vector3(-.027,.112,-.370))<.003 and rear.distance_to(Vector3(.077,.112,.370))<.003,"Ankles moved off their deck marks")
		check(position_of(skel,"ShinR").z-position_of(skel,"ShinL").z>.70,"Both bent knees point along one line")
		check(position_of(skel,"HandL").x-position_of(skel,"HandR").x>.20,"Both balancing arms read as one from the chase view")
		check(model.camera_anchor_world().distance_to(skel.to_global(position_of(skel,"Chest")))<.001,"Camera lost the actual chest anchor")
	else:
		failures.append("Missing live skin rig")
	for f in failures: printerr("FAIL: ",f)
	if failures.is_empty(): print("Rider / board art, stance and mesh budgets passed.")
	model.free()
	quit(0 if failures.is_empty() else 1)

func position_of(s:Skeleton3D,n:String) -> Vector3:
	return s.get_bone_global_pose(s.find_bone(n)).origin
