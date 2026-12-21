extends SceneTree

const PATH := "res://water/v2/navigable_field.gd"

func _initialize() -> void:
	var src: Script = load(PATH) if ResourceLoader.exists(PATH) else null
	if src == null:
		printerr("missing common render / rider water adapter")
		quit(1)
		return
	var f: RefCounted = src.new()
	var ok: bool = f.reset()
	for i in 420:
		ok = f.advance(1.0/60.0) and ok
	var p := Vector3(3.0,0.0,-32.0)
	var height: float = f.sample_height(p.x,p.z,f.time())
	var v: Vector3 = f.sample_velocity(p.x,p.z,f.time())
	var layers: Array = f.fluid_segments(p,f.time())
	var n: Vector3 = f.sample_normal(p.x,p.z,f.time())
	ok = ok and absf(f.time()-7.0) < 1e-8 and f.epoch() == 840
	ok = ok and layers.size()==1 and absf(float(layers[0].top_y)-height)<1e-7
	ok = ok and layers[0].velocity.is_equal_approx(v) and n.is_normalized()
	ok = ok and f.fluid_segments(Vector3(0,0,20),f.time()).is_empty()
	ok = ok and f.advance(0.0) and f.epoch() == 840
	ok = ok and not f.shell_contact(p,f.time(),0.15)
	print("field adapter: epoch=",f.epoch(),", water y=",height,", velocity=",v,", pass=",ok)
	quit(0 if ok else 1)
