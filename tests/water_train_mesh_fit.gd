extends SceneTree
# Compare the actual indexed triangles / packed texels with the collision face,
# on and between mesh columns. A numerically exact atlas alone is not enough:
# a large gap between adjacent rows can hide a crest from the player.
const State := preload("res://water/v2/coastal_state.gd")
const Surface := preload("res://water/v2/surface_mesh.gd")
const Plunge := preload("res://water/v2/plunging_wave.gd")

func _initialize() -> void: call_deferred("_run")

func _run() -> void:
	var compact := "--compact" in OS.get_cmdline_user_args()
	var sea := State.new()
	if not sea.reset(compact) or (compact and not sea.start_swell()):
		quit(1)
		return
	sea.plunge = Plunge.new()
	sea.plunge.origin = sea.tick * sea.step_seconds
	var body := Surface.new()
	root.add_child(body)
	if not body.configure(sea, ShaderMaterial.new(), ShaderMaterial.new()):
		quit(1)
		return
	var worst := Vector4.ZERO
	var sampled := 0
	var large_miss := 0
	var sorted := true
	var peak := 0.0
	var max_contact_error := 0.0
	var contact_count := 0
	for sample_idx in 121: # 0..60s: include handoffs, including a new owner of the lip
		if sample_idx:
			for i in roundi(.5 / sea.step_seconds):
				if not sea.step(): quit(1);return
		var focus := Vector2(sin(sample_idx*.081)*30.0,-32.0)
		var t := sea.tick * sea.step_seconds
		focus.y = clampf(sea.plunge.crest(focus.x,t,sample_idx%2)+3.5*sin(sample_idx*.23),-144.0,-7.0)
		if not body.sync(sea.tick,focus): quit(1);return
		for i in range(1,body._zs.size()):
			sorted = sorted and body._zs[i]>body._zs[i-1]
		for dx in [-14.14,-7.17,-2.62,0.0,4.21,8.48,14.23]:
			var x: float = focus.x+dx
			for iz in range(-147,-6):
				var z := float(iz)+.21
				var real_y := sea.surface_at(x,z)
				if real_y < 1.6: continue
				peak=maxf(peak,real_y)
				var visible_y := triangle_height(body, Vector3(x,0,z))
				var err := absf(visible_y-real_y)
				sampled += 1
				if err>.5: large_miss += 1
				if err>worst.w: worst=Vector4(x,z,sample_idx*.5,err)
		for dx in [-1.6,0.0,1.63]:
			for dz in [-1.8,0.0,1.77]:
				var q := Vector3(focus.x+dx,0.0,focus.y+dz)
				var h := sea.surface_at(q.x,q.z)
				if h < 1.6: continue
				max_contact_error = maxf(max_contact_error,absf(h-triangle_height(body,q)))
				contact_count += 1
	print("TRAIN_MESH ", "compact" if compact else "desktop", " samples=",sampled,
			" error>0.5m=",large_miss," worst [x,z,t,err]=",worst," rows=",body._zs.size()," peak=",peak," contact N=",contact_count," worst=",max_contact_error)
	var ok := sampled > 100 and peak > 20.0 and contact_count > 100 and max_contact_error < .15 and sorted and large_miss == 0 and body._zs.size()==66
	body.free()
	quit(0 if ok else 1)

func triangle_height(ocean,p:Vector3) -> float:
	var xs:PackedFloat64Array=ocean._world_xs
	var zs:PackedFloat64Array=ocean._zs
	var ix:=clampi(xs.bsearch(p.x)-1,0,xs.size()-2)
	var iz:=clampi(zs.bsearch(p.z)-1,0,zs.size()-2)
	var u:=inverse_lerp(xs[ix],xs[ix+1],p.x)
	var v:=inverse_lerp(zs[iz],zs[iz+1],p.z)
	var m:=xs.size()
	var k:=ix+iz*m
	if u+v<=1.0:
		return height_at(ocean,k)*(1-u-v)+height_at(ocean,k+1)*u+height_at(ocean,k+m)*v
	return height_at(ocean,k+m+1)*(u+v-1)+height_at(ocean,k+1)*(1-v)+height_at(ocean,k+m)*(1-u)

func height_at(ocean,index:int) -> float:
	var word:int=ocean._bytes[index*4]*256+ocean._bytes[index*4+1]
	return ocean.HEIGHT_MIN+word/65535.0*ocean.HEIGHT_SPAN
