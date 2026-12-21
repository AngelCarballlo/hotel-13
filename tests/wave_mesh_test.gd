extends SceneTree
## Geometric integration test: ray intersections use the actual ArrayMesh vertices/indices.
const W := preload("res://ocean/wave_field.gd")
var errors: PackedStringArray = []
var checks := 0

func check(ok: bool, why: String) -> void:
	checks+=1
	if not ok and errors.size()<12:
		errors.append(why)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var url := "res://ocean/breaker.gd"
	check(ResourceLoader.exists(url),"Breaking-wave renderer missing: empty air, no navigable geometry")
	if not errors.is_empty():
		finish()
		return
	W.configure(0.55,0)
	var node: Node3D = load(url).new()
	var material := StandardMaterial3D.new()
	node.set_water_material(material)
	root.add_child(node)
	var spindrift: MultiMeshInstance3D = node.get_node_or_null("CrestSpindrift")
	check(spindrift!=null and spindrift.multimesh!=null,"No breaking-crest spindrift tied to actual wave geometry")
	if spindrift!=null:
		check(spindrift.multimesh.instance_count>=40 and spindrift.multimesh.instance_count<=128,"Mist must use one small bounded instance batch")
	var min_room := INF
	var worst_difference := 0.0
	for t in [0.0, 3.27, 8.5, 14.82]:
		var cx: float = W.pocket_x_near(6.5*t+134.0*int(t>11.0),t)
		node.set_focus_x(cx)
		node.apply_time(t)
		if spindrift!=null:
			check(spindrift.visible and absf(spindrift.global_position.x-cx)<115,"Mist zone not following the relevant break")
		var pieces := node.find_children("*","MeshInstance3D",true,false)
		check(pieces.size()>=2,"Far and near pockets should coexist; no snap at tile boundary")
		var nearest: MeshInstance3D
		for piece: MeshInstance3D in pieces:
			if nearest==null or absf(piece.global_position.x-cx)<absf(nearest.global_position.x-cx):
				nearest=piece
		check(nearest!=null and nearest.mesh!=null,"No triangle mesh for actual breakpoint")
		if nearest==null or nearest.mesh==null:
			continue
		check(nearest.material_override==material,"Ocean and overhang must accept identical water material")
		var m: ArrayMesh = nearest.mesh
		check(m.get_surface_count()==1,"Expected one indexed draw surface per crest, not a draw per triangle")
		var a := m.surface_get_arrays(0)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
		check(vs.size()>400 and ix.size()>1000,"Curl geometry too sparse for a faceted mobile silhouette")
		check(vs.size()<3900 and ix.size()<22000,"Near overhang exceeds its mobile topology budget")
		check(col.size()==vs.size(),"Missing per-vertex foam/curl/lip coordinates")
		var edge_x := INF
		for vertex in vs:
			edge_x=minf(edge_x,vertex.x)
		var largest_edge_mask:=0.0
		for vi in vs.size():
			if vs[vi].x<edge_x+.07:
				largest_edge_mask=maxf(largest_edge_mask,col[vi].g)
		check(largest_edge_mask<.03,"Oldest break end is a hard rectangular shader patch")
		var has_weld := false
		for vertex in vs:
			var wp := nearest.global_transform*vertex
			if absf(wp.x-cx)<3.0 and wp.z<W.crest_z(wp.x,t)-.15 and wp.y<W.sample_height(wp.x,wp.z,t)-.07:
				has_weld=true
				break
		check(has_weld,"No submerged lap behind crest: rasterized water bed and roof can show a sky seam")
		var low_foam := 1.0
		var high_foam := 0.0
		var inner_count := 0
		for c in col:
			if c.a < 0.6:
				inner_count+=1
			low_foam=minf(low_foam,c.r)
			high_foam=maxf(high_foam,c.r)
		check(inner_count>vs.size()/3 and inner_count<vs.size()*2/3,"Underside cannot be shaded separately from sunlit roof")
		check(high_foam-low_foam>0.35,"Uniform blanket of white; foam must follow lip and closeout")
		for offset in [-5.6,-1.7,2.4,6.1]:
			var p := W.tube_lane(cx+offset,t)
			var roof := first_ceiling(p,nearest.global_transform,vs,ix)
			check(roof!=INF,"Rendered tube has a hole on intended ride line")
			if roof!=INF:
				var room := roof-p.y
				var delta_y := absf(room-W.tube_clearance(p.x,p.z,t))
				min_room=minf(min_room,room)
				worst_difference=maxf(worst_difference,delta_y)
				check(room>2.00,"Rider collides with real triangle roof (%.3f m)"%room)
				check(delta_y<0.145,"Physics roof and rendered triangles differ by %.3f m"%delta_y)
		var shoulder := W.tube_lane(cx+37.0,t)
		check(first_ceiling(shoulder,nearest.global_transform,vs,ix)==INF,"Shoulder has no physically open path")
	node.free()
	print("ray vs drawn triangles: lowest actual roof %.3f m; maximum sampler delta %.3f m"%[min_room,worst_difference])
	finish()

func first_ceiling(p: Vector3,xf: Transform3D,vs: PackedVector3Array,ix: PackedInt32Array) -> float:
	var ceiling_y := INF
	var local := xf.affine_inverse()*(p+0.12*Vector3.UP)
	for k in range(0,ix.size(),3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(local,Vector3.UP,vs[ix[k]],vs[ix[k+1]],vs[ix[k+2]])
		if hit != null:
			ceiling_y=minf(ceiling_y,(xf*Vector3(hit)).y)
	return ceiling_y

func finish() -> void:
	for err in errors:
		printerr("FAIL: ",err)
	print("breaker mesh: ",checks," checks; ","PASS" if errors.is_empty() else "FAIL")
	quit(0 if errors.is_empty() else 1)
