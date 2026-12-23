extends SceneTree
# Long-game integration, with actual water epochs and touches between lip and face.
# Run twice: default (native) and -- --compact (prewarmed, 30 Hz).
const World := preload("res://main.tscn")
var ok := true
var hits := 0
var last_hit := -INF
var impact_groups := 0
var max_material_speed := 0.0

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var w = World.instantiate()
	root.add_child(w)
	w.set_physics_process(false)
	w.sound.set_muted(true)
	var hz := Engine.physics_ticks_per_second
	var origin: float = w.sim_time
	var high := [false,false,false]
	var counts := [0,0,0]
	var lull := [0.0,0.0,0.0]
	var max_lull := [0.0,0.0,0.0]
	var xs := PackedFloat64Array([-6.0,0.0,5.0])
	var zs := PackedFloat64Array([-28.0,-25.0,-22.0])
	w.breaker.reentry.connect(func(point:Vector3,v:Vector3,_radius:float,impulse:float,_age:float):
		hits += 1
		if w.sim_time-last_hit>2.0: impact_groups+=1
		last_hit=w.sim_time
		if v.y>=0 or impulse<=0 or absf(w.water_v2.coastal.surface_at(point.x,point.z)-point.y)>.01: ok=false
	)
	for frame in range(75*hz):
		# Suppress GPU submits in this headless measurement, not simulation steps.
		if not w.step_simulation(1.0/hz,true):
			ok=false
			break
		var elapsed:float=w.sim_time-origin
		# Use physical swell phase: public free play starts with a train
		# approaching; the historical strict replay starts at phase zero.
		var swell_time:float=w.sim_time-w.water_v2.coastal.plunge.origin
		if swell_time>33 and swell_time<46 and frame%roundi(hz/10.)==0:
			# A fixed probe can see a >12 m/s change; board and spray must
			# receive the material derivative, not a hard-clipped Eulerian one.
			for z in range(-65,-22,2):
				var field=w.water_v2
				var step:float=field.N_EPS
				var s:Vector4=field.coastal.face_at(0,z)
				var old:Vector4=field.coastal.previous_face(0,z)
				var slope:float=(field.sample_height(0,z+step,w.sim_time)-field.sample_height(0,z-step,w.sim_time))/(2.*step)
				var current:Vector3=field.sample_velocity(0,z,w.sim_time)
				var slope_x:float=(field.sample_height(step,z,w.sim_time)-field.sample_height(-step,z,w.sim_time))/(2.*step)
				var vertical:float=(s.x-old.x)/field.coastal.step_seconds+current.z*slope+current.x*slope_x
				if absf(Vector2(current.x,current.z).length()-absf(s.y))>.001: ok=false
				max_material_speed=maxf(max_material_speed,absf(vertical))
				if absf(current.y-vertical)>.01: ok=false
		for i in xs.size():
			var state:Vector4=w.water_v2.coastal.face_at(xs[i],zs[i])
			var good:bool=state.z>.8 and w.water_v2.wave_energy(xs[i],zs[i],w.sim_time)>.30
			if good and not high[i]:
				max_lull[i]=maxf(max_lull[i],lull[i])
				counts[i]+=1
			lull[i]=0.0 if good else lull[i]+1.0/hz
			high[i]=good
	for i in xs.size():
		ok = ok and counts[i]>=7 and maxf(max_lull[i],lull[i]) <= 13.0
	ok = ok and w.sim_time-origin>74.9 and hits>30 and impact_groups>=6 and max_material_speed>12.01
	print("LIVE SWELL ",hz," Hz; seconds ",w.sim_time-origin,"; arrivals ",counts,"; longest intervals below catch energy ",max_lull,"; reentries ",hits," in ",impact_groups," groups; material max ",max_material_speed,"; pass ",ok)
	quit(0 if ok else 1)
