extends SceneTree
## The water mesh is displaced in world space; its visibility bounds must follow
## the surf session, not the original beach. Check the shader grid's actual extents.
const Sea := preload("res://water/analytic/sea_view.gd")
const Field := preload("res://water/v3/wave_field.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var sea := Sea.new()
	root.add_child(sea)
	var field := Field.new()
	for x:float in [-5400., -5055., -192.05, 0., 64.01, 5055., 5400.]:
		for z:float in [-1350., -22., 20., 350.]:
			var p := Vector3(x,0.,z)
			sea.advance(0.,p,Vector3.ZERO)
			var bulk: AABB = sea.get_node("Sea").custom_aabb
			var lips: AABB = sea.get_node("Breaking lips").custom_aabb
			var spray: AABB = sea.get_node("Spindrift").custom_aabb
			for dx:float in [-853., 0., 853.]:
				for dz:float in [-872., 0., 872.]:
					var w := Vector3(x+dx,0.,minf(18.,z+dz))
					w.y = field.sample_height(w.x,w.z,0.)
					if not bulk.has_point(w):
						printerr("Sea outside visibility bounds: ",p," misses ",w); quit(1);return
			for dx:float in [-95.,0.,95.]:
				for offset:int in [-1,0,1]:
					if not lips.has_point(field.lip_at(x+dx,.65,0.,offset)):
						printerr("Lip outside visibility bounds at ",p);quit(1);return
			if not spray.has_point(Vector3(x,1.,z)):
				printerr("Rail spray outside visibility bounds at ",p);quit(1);return

	var mat: ShaderMaterial = sea.get_node("Sea").material_override
	sea.advance(1.,Vector3(5400,0,-18),Vector3(0,0,7))
	var slow:float = mat.get_shader_parameter("wet_speed")
	sea.advance(2.,Vector3(5404,0,-19),Vector3(8,0,9),true,1.,false)
	if mat.get_shader_parameter("sea_time")!=1. or mat.get_shader_parameter("focus")!=Vector2(5400,-18) or slow>=float(mat.get_shader_parameter("wet_speed")):
		printerr("Physics overwrote the render snapshot or the wake lost its speed range");quit(1);return
	sea.set_visual_frame(1.5,Vector2(5402.,-18.5))
	if mat.get_shader_parameter("sea_time")!=1.5 or mat.get_shader_parameter("focus")!=Vector2(5402.,-18.5):
		printerr("Interpolated presentation frame missing");quit(1);return
	print("analytic_ocean_travel: OK (28 coast/offshore locations, wake and render clock)")
	sea.free();quit()
