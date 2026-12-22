extends SceneTree
## Deterministic touch-only replay. Run with -- --compact [profile|oblique|ride] /tmp/frames
## Without a directory this checks the ride headlessly. Use --compact hit for the late turn.
const World := preload("res://main.tscn")
var cam: Camera3D
var cut:ImmediateMesh
var impacts := 0
var coverage := 0
var current_ticks := 0
var start_x := 0.0
var best_ticks := 0
var best_run_m := 0.0
var has_continuous_ride := false
var fastest := 0.0
var lowest := INF
var climb := 0.0
var failed := false
var max_surface_error := 0.0
var peak_height := 0.0
var first_height := 0.0
var clear_span := 0.0
var peeling := false
var framed_ticks := 0
var framed_samples := 0
var first_hit := INF
var last_hit := -INF

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var w = World.instantiate()
	root.add_child(w)
	w.set_physics_process(false)
	w.sound.set_muted(true)
	var args := OS.get_cmdline_user_args()
	var profile := "profile" in args
	var oblique := "oblique" in args
	var capture := profile or oblique or "ride" in args
	var every := 10 if "draft" in args else 1
	var folder := args[-1] if capture else ""
	if capture: DirAccess.make_dir_recursive_absolute(folder)
	if profile or oblique:
		cam = Camera3D.new()
		root.add_child(cam)
		cam.current=true
		cam.fov=38
		if profile:
			cut=ImmediateMesh.new()
			cam.near=12.0
			var cap := MeshInstance3D.new()
			cap.mesh=cut
			var mat := StandardMaterial3D.new()
			mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.cull_mode=BaseMaterial3D.CULL_DISABLED
			mat.albedo_color=Color("#106474")
			cap.material_override=mat
			root.add_child(cap)
	w.breaker.reentry.connect(func(point,velocity,_r,impulse,_age):
		impacts+=1
		first_hit=minf(first_hit,w.water_v2.time())
		last_hit=maxf(last_hit,w.water_v2.time())
		if velocity.y>=0 or impulse<=0 or absf(w.water_v2.coastal.surface_at(point.x,point.z)-point.y)>.01:
			failed=true
	)
	var first := root.get_visible_rect().size*.50
	var r = w.rider
	var touch := InputEventScreenTouch.new()
	touch.index=0
	touch.position=first
	touch.pressed=true
	root.push_input(touch,true)
	var hz := Engine.physics_ticks_per_second
	var hit := "hit" in args
	# Different run-up on the cold native sea and pre-warmed compact sea.
	var turn := 8.42 if hz==30 else 7.82
	var late_turn := 8.94 if hz==30 else 8.10
	for tick in range(1,15*hz+1):
		var t:=float(tick)/hz
		var drag:=InputEventScreenDrag.new()
		drag.index=0
		var dir:=Vector2(-.18,-1) if t<turn else Vector2(1,.1)
		if t>12.4:dir=Vector2(1,-.28)
		if t>13.25:dir=Vector2(1,.55)
		if hit: dir=Vector2(-.18,-1) if t<late_turn else Vector2(1,1.1)
		drag.position=first+dir.normalized()*minf(180,first.y*.9)
		root.push_input(drag,true)
		if not w.step_simulation(1.0/hz):
			failed=true
			break
		if r.state==&"wipeout":
			if hit: break
			failed=true
		if tick==5*hz or tick==roundi(11.6*hz):
			var sea=w.water_v2.coastal
			var centre:float=sea.plunge.crest(0,w.sim_time)
			var height:float=sea.surface_at(0,centre)
			if tick==5*hz:
				first_height=height
			else:
				peak_height=height
				var upper:float=sea.surface_at(0,centre+.45)-sea.surface_at(0,centre+1.45)
				var toe:float=sea.surface_at(0,centre+3.4)-sea.surface_at(0,centre+4.4)
				if upper<toe+.5: failed=true
				for i in 50:
					var z:=centre+i*.1
					var roof:float=w.breaker.roof_at(0,z)
					if not is_finite(roof) or roof-sea.surface_at(0,z)<1.7: continue
					var inside:=Vector3(0,roof-.75,z)
					if w.breaker.shell_contact(inside,w.sim_time,.10): continue
					if not w.breaker.shell_contact(Vector3(0,roof,z),w.sim_time,.05): failed=true
					clear_span+=.1
				peeling=impacts>0 and w.breaker.breaker_strength(0)>.8 and w.breaker.breaker_strength(13)<.1
		if r.state==&"surf" and r.position.z< -6:
			var height:float=w.water_v2.sample_height(r.position.x,r.position.z,w.sim_time)
			max_surface_error=maxf(max_surface_error,absf(height-triangle_height(w.ocean,r.position)))
		if r.state==&"surf" and r.tube_amount>.45:
			if current_ticks==0: start_x=r.position.x
			current_ticks+=1
			coverage+=1
			var distance:float=r.position.x-start_x
			if current_ticks>best_ticks:
				best_ticks=current_ticks
				best_run_m=distance
			if current_ticks>=hz and distance>5.0:
				has_continuous_ride=true
		else:
			current_ticks=0
		# Once the lens has settled, the *real* roof and both longitudinal ends
		# of the board must be in shot together; mere cover in the state is not enough.
		if not hit and current_ticks>=ceili(.65*hz):
			var roof:float=w.breaker.roof_at(r.position.x,r.position.z)
			if is_finite(roof) and roof>r.position.y+2.0:
				framed_samples+=1
				var board:Node3D=w.surfer.get_node("Salitre")
				var roof_p:=Vector3(r.position.x,roof,r.position.z)
				if on_screen(w.chase,roof_p) and on_screen(w.chase,board.to_global(Vector3(0,0,-1.095))) and on_screen(w.chase,board.to_global(Vector3(0,0,.968))):
					framed_ticks+=1
		if r.state==&"surf":
			if coverage>0:
				fastest=maxf(fastest,Vector2(r.velocity.x,r.velocity.z).length())
				if t>12.2:
					lowest=minf(lowest,r.position.y)
					climb=maxf(climb,r.position.y-lowest)
		if tick%15==0 and t>=10: print(t," ",r.state," ",r.position," cover ",r.tube_amount)
		if not capture or tick%every!=0 or t<(7.0 if oblique else 5.0): continue
		var z:float=w.breaker.plunge.crest(0,w.sim_time)
		if profile:
			cam.position=Vector3(-12.015,1.60,z+2.55)
			cam.look_at(cam.position+Vector3.RIGHT)
			draw_section(w,z)
		if oblique:
			var target:=Vector3(4.0*smoothstep(10.0,13.5,t),1.35,z+2.9)
			cam.position=target+Vector3(11,1.45,7.8)
			cam.look_at(target)
		await process_frame
		await RenderingServer.frame_post_draw
		var path:="%s/%04d.png"%[folder,tick]
		if root.get_texture().get_image().save_png(path)!=OK: failed=true
	print("rise ",first_height," -> ",peak_height," clear width ",clear_span," peeling ",peeling," touchdown spread ",last_hit-first_hit," max triangle deviation ",max_surface_error)
	if not hit and (peak_height<4.5 or peak_height-first_height<1.0 or clear_span<3.2 or not peeling or last_hit-first_hit<1.0 or max_surface_error>.10):
		failed=true
	if not hit and (framed_samples<ceili(hz*.25) or framed_ticks<.80*framed_samples):
		failed=true
	print("settled frames with physical roof + whole board: ",framed_ticks,"/",framed_samples)
	var passed:bool=not failed and has_continuous_ride and fastest>5.0 and climb>.18 and impacts>0 and r.tube_amount<.05 and r.state==&"surf"
	if hit:
		passed = not failed and r.state==&"wipeout" and r.last_landing.reason=="lip" and r.last_landing.impact>2.8
		print("late turn ",r.last_landing)
	print("longest continuous ride ",float(best_ticks)/hz," s / ",best_run_m," m; total tube ticks ",coverage," speed ",fastest," ascent ",climb," impacts ",impacts," pass ",passed)
	touch.pressed=false
	root.push_input(touch,true)
	w.queue_free()
	if cam: cam.queue_free()
	cut=null
	await process_frame
	await process_frame
	quit(0 if passed else 1)

func on_screen(camera:Camera3D, p:Vector3)->bool:
	if camera.is_position_behind(p): return false
	var uv:=camera.unproject_position(p)/camera.get_viewport().get_visible_rect().size
	return uv.x>.01 and uv.x<.99 and uv.y>=0.0 and uv.y<.99

# Fill only the cut at x=0. No interpolated control points or independent
# curve: the two edges come straight from the rendered section's buffers.
func draw_section(w,z:float) -> void:
	cut.clear_surfaces()
	cut.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var sea=w.water_v2.coastal
	var prior:=Vector3.ZERO
	for i in 161:
		var at:=z-8.0+i*.125
		var p:=Vector3(0,sea.surface_at(0,at),at)
		if i>0: quad(prior,p,Vector3(0,-6,at),Vector3(0,-6,prior.z))
		prior=p
	var b=w.breaker
	var section=b._sections[roundi(b._coordinate(0.0))]
	if section.strength>b.ACTIVE:
		for i in b.PARTS:
			quad(section.inner[i],section.inner[i+1],section.outer[i+1],section.outer[i])
	cut.surface_end()

func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3) -> void:
	for v in [a,b,c,a,c,d]: cut.surface_add_vertex(v)

# Read back the packed vertex heights, then interpolate on the actual mesh
# diagonal. Compare against the controller's surface, not the board COM.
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
