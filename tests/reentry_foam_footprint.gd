extends SceneTree
# At an identical impact point only the incoming direction/spread change.
const Bank := preload("res://water/v2/impact_foam.gd")
class StillWater:
	func face_at(_x:float, _z:float) -> Vector4: return Vector4.ZERO

func _initialize() -> void:
	var sea:=StillWater.new()
	var a:=Bank.new()
	var b:=Bank.new()
	var small:=Bank.new()
	var quiet:=Bank.new()
	var at:=Vector3(0,0,-18)
	a.deposit(at,Vector3(5,-4,0),.75,16,.4)
	b.deposit(at,Vector3(0,-4,5),.75,16,.4)
	small.deposit(at,Vector3.ZERO,.32,16,.4)
	quiet.deposit(at,Vector3(5,-4,0),.75,0,.4)
	for index in 15:
		for field in [a,b,small,quiet]: field.step(1./30.,sea)
	var u:=moments(a)
	var v:=moments(b)
	var w:=moments(small)
	var ok:=u.x>64.2 and v.y>40.2 and u.z>u.w*1.6 and v.w>v.z*1.6 and w.z<u.z and quiet.parcels.is_empty()
	for index in 85: a.step(1./30.,sea)
	ok=ok and a.parcels.is_empty() and a.pixels.count(0)==a.pixels.size()
	print("Incoming x/z plume: ",u," / ",v," compact low-energy footprint ",w,"; expired atlas clear: ",ok)
	quit(0 if ok else 1)

func moments(field) -> Vector4:
	var stats:=Vector4.ZERO
	var weight:=0.0
	for y in field.HEIGHT:
		for x in field.WIDTH:
			var v:float=field.pixels[y*field.WIDTH+x]
			weight+=v
			stats+=v*Vector4(x+.5,y+.5,(x+.5)*(x+.5),(y+.5)*(y+.5))
	stats/=maxf(1.,weight)
	stats.z-=stats.x*stats.x
	stats.w-=stats.y*stats.y
	return stats
