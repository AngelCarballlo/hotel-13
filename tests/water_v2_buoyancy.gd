extends SceneTree
## Standalone acceptance: godot --headless --path . -s res://tests/water_v2_buoyancy.gd
## All fixtures are analytic volumes; none moves or teleports the production rider.

const MASS := 82.0 # 4 x 0.04 m³ in 1025 kg/m³ sea water, half submerged.
const DT := 1.0 / 120.0
var checks := 0
var failures: PackedStringArray = []
var solver_script: Script

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)

func _initialize() -> void: call_deferred("run")

func sea_layer(bottom: float, top: float, normal := Vector3.UP, velocity := Vector3.ZERO) -> Dictionary:
	return {"bottom_y": bottom, "top_y": top, "normal": normal, "velocity": velocity}

func flat(_point: Vector3, _t: float) -> Array[Dictionary]:
	return [sea_layer(-INF, 0.0)]

func lip(_point: Vector3, _t: float) -> Array[Dictionary]:
	return [sea_layer(-INF,0.0), sea_layer(2.40,2.70,Vector3(0,0.82,0.57).normalized())]

func face(point: Vector3, _t: float) -> Array[Dictionary]:
	return [sea_layer(-INF, point.z * 0.48, Vector3(0,1,-0.48).normalized())]

func boat_hull():
	var solver = solver_script.new()
	for x in [-0.31,0.31]:
		for z in [-0.76,0.76]:
			solver.add_probe(Vector3(x,-0.13,z),0.14,0.04,0.09)
	return solver

func benchmark(pose: Transform3D, count: int) -> void:
	# Optional native reference measurement, not a physical-phone/scene gate.
	# 2 occupied intervals exercise a heavier case than a single calm surface.
	var field := func(point: Vector3, time: float) -> Array[Dictionary]:
		var bed := 0.01 * sin(point.z + time)
		return [sea_layer(-INF,bed),sea_layer(bed+0.02,bed+0.06,Vector3.UP,Vector3(0.7,0.02,0.1))]
	var solver = boat_hull()
	if count == 6:
		solver.add_probe(Vector3(-0.31,-0.13,0),0.14,0.04,0.09)
		solver.add_probe(Vector3(0.31,-0.13,0),0.14,0.04,0.09)
	var samples := PackedInt64Array()
	var checksum := 0.0
	for i in 5300:
		var start := Time.get_ticks_usec()
		var wrench = solver.evaluate(pose,Vector3(1.7,-0.4,0.2),Vector3(0.1,0.4,0.2),MASS,field,i*DT)
		var elapsed := Time.get_ticks_usec() - start
		checksum += wrench.force.y
		if i >= 300: samples.append(elapsed)
	samples.sort()
	print("buoyancy benchmark %d probes 2 fluid layers (%d samples): p50=%dus p95=%dus p99=%dus checksum=%.1f" % [count,samples.size(),samples[2499],samples[4749],samples[4949],checksum])

func run() -> void:
	solver_script = load("res://water/v2/buoyancy.gd")
	if not solver_script:
		quit(1)
		return
	var solver = boat_hull()
	var pose := Transform3D(Basis.IDENTITY,Vector3(0,0.13,0))
	var equilibrium = solver.evaluate(pose,Vector3.ZERO,Vector3.ZERO,MASS,flat,0.0)
	check(absf(equilibrium.submerged_volume_m3-0.08)<0.00001,"Half submerged at the analytically expected draft")
	check(equilibrium.force.length()<0.01 and equilibrium.torque.length()<0.01,"Displaced weight cancels body weight without an artificial lateral force")
	var section = solver_script.new()
	section.add_probe(Vector3.ZERO,0.2,0.10,0.09)
	var quarter := Transform3D(Basis.IDENTITY,Vector3.UP*0.10)
	var cap = section.evaluate(quarter,Vector3.ZERO,Vector3.ZERO,MASS,flat,0.0)
	check(absf(cap.submerged_volume_m3 - 0.015625) < 0.000001, "A quarter-height ellipse slice displaces the true spherical-cap fraction, not a linear spring")
	var timed_sample := func(_p:Vector3,t:float)->Array[Dictionary]: return [sea_layer(-INF,0.32*sin(t),Vector3.UP,Vector3.UP*0.32*cos(t))]
	var t := 1.13
	var following := pose.translated(Vector3.UP*0.32*sin(t))
	var along_water = solver.evaluate(following,Vector3.UP*0.32*cos(t),Vector3.ZERO,MASS,timed_sample,t)
	check(along_water.force.length() < 0.02 and absf(along_water.wetted_fraction-0.5)<0.00001,"Both draft and current sample the same supplied clock on a moving face")
	var lifted := pose.translated(Vector3.UP*0.055)
	var sunk := pose.translated(Vector3.DOWN*0.055)
	check(solver.evaluate(lifted,Vector3.ZERO,Vector3.ZERO,MASS,flat,0).force.y<-100.0,"Lifting above equilibrium makes gravity win")
	check(solver.evaluate(sunk,Vector3.ZERO,Vector3.ZERO,MASS,flat,0).force.y>100.0,"Compressing below equilibrium produces a restoring buoyant force")
	var fall := pose.translated(Vector3.UP*0.36)
	var v := Vector3.ZERO
	for i in 1020:
		var f = solver.evaluate(fall,v,Vector3.ZERO,MASS,flat,float(i)*DT)
		v += f.force / MASS * DT
		fall.origin += v * DT
	check(absf(fall.origin.y-0.13)<0.026 and absf(v.y)<0.075,"A dropped board settles on the expected draft without a spring attaching it to the surface")
	print("heave equilibrium from drop: COM-y=%.4f, vertical m/s=%.4f" % [fall.origin.y,v.y])
	var bank := Transform3D(Basis(Vector3.BACK,0.43), pose.origin)
	var edge = solver.evaluate(bank,Vector3.ZERO,Vector3.ZERO,MASS,flat,0.0)
	check(edge.torque.z < -55.0,"Dry high rail and flooded low rail create restoring roll torque")
	check(edge.submerged_volume_m3 < 0.12,"A hull tipping out of the water cannot receive its full submerged volume")
	var angle := 0.43
	var angular_speed := 0.0
	var center_y := pose.origin.y
	var heave := 0.0
	for i in 1020:
		var tilted := Transform3D(Basis(Vector3.BACK,angle),Vector3(0,center_y,0))
		var damping = solver.evaluate(tilted,Vector3.UP*heave,Vector3.BACK*angular_speed,MASS,flat,float(i)*DT)
		angular_speed += damping.torque.z / 3.8 * DT
		angle += angular_speed * DT
		heave += damping.force.y / MASS * DT
		center_y += heave * DT
	check(absf(angle)<0.025 and absf(angular_speed)<0.065,"Hydrostatic torque and drag settle a banked hull without an orientation lock")
	print("roll equilibrium from bank: angle=%.4f rad, angular=%.4f rad/s" % [angle,angular_speed])
	var pitch := Transform3D(Basis(Vector3.RIGHT,0.17), pose.origin)
	check(solver.evaluate(pitch,Vector3.ZERO,Vector3.ZERO,MASS,flat,0).torque.x < -110.0,"Nose out of the water creates restoring pitch torque")
	var steep = solver.evaluate(pose,Vector3.ZERO,Vector3.ZERO,MASS,face,0.0)
	check(absf(steep.force.x)+absf(steep.force.z)<0.001 and absf(steep.torque.x)>30.0,"Slope changes contact and pitch; it cannot tilt Archimedes or add horizontal thrust")
	var dry = solver.evaluate(pose.translated(Vector3.UP*0.74),Vector3(2,-2,0),Vector3(0,1,1),MASS,flat,1.0)
	check(dry.submerged_volume_m3==0.0 and dry.force.is_equal_approx(Vector3.DOWN*MASS*9.81) and dry.torque==Vector3.ZERO,"An airborne hull keeps gravity but loses water forces and torques immediately")
	var gap = solver.evaluate(pose.translated(Vector3.UP*1.25),Vector3(3,-1,0),Vector3(0,0.6,0),MASS,lip,0)
	check(gap.buoyancy==Vector3.ZERO and gap.viscous_drag==Vector3.ZERO and gap.effective_drag==Vector3.ZERO,"A real roof above the barrel does not turn its air gap into water")
	var shell = solver.evaluate(pose.translated(Vector3.UP*2.52),Vector3.ZERO,Vector3.ZERO,MASS,lip,0)
	check(shell.submerged_volume_m3>0.14 and shell.buoyancy.y>1300.0,"The actual finite-thickness sheet does displace liquid when a probe meets it")
	var past_lip = solver.evaluate(pose.translated(Vector3.UP*2.91),Vector3.ZERO,Vector3.ZERO,MASS,lip,0)
	check(past_lip.submerged_volume_m3==0.0,"A probe above the upper sheet or between surfaces remains dry")
	var close_out = solver.evaluate(pose,Vector3.ZERO,Vector3.ZERO,MASS,
		func(_p:Vector3,_t:float)->Array[Dictionary]: return [sea_layer(-INF,0.0),sea_layer(-0.09,0.0)],0)
	check(absf(close_out.submerged_volume_m3-0.08)<0.00001,"Intersecting layers at closeout are not counted twice")
	var wave_speed := Vector3(1.7,0,0.42)
	var current := func(_p:Vector3,_t:float)->Array[Dictionary]: return [sea_layer(-INF,0.0,Vector3.UP,wave_speed)]
	check(solver.evaluate(pose,Vector3.ZERO,Vector3.ZERO,MASS,current,0).effective_drag.dot(wave_speed)>4.0,"Moving water can carry a stationary board")
	check(solver.evaluate(pose,wave_speed,Vector3.ZERO,MASS,current,0).force.length()<0.02,"Velocity matching the current removes hydrodynamic relative drag")
	var linear := Vector3(2.5,-0.4,1.3)
	var omega := Vector3(1.2,0.9,-0.3)
	var low = solver.evaluate(pose,linear,omega,MASS,flat,0)
	check(low.viscous_drag.dot(linear)+low.effective_drag.dot(linear)+low.drag_torque.dot(omega)<0.0,"Drag including the moment opposes motion in still water; no energy is supplied")
	solver.dynamic_viscosity_pa_s = 1.0
	var thick = solver.evaluate(pose,linear,omega,MASS,flat,0)
	check(thick.viscous_drag.length()>low.viscous_drag.length()*50.0 and thick.effective_drag.is_equal_approx(low.effective_drag) and thick.buoyancy.is_equal_approx(low.buoyancy),"Changing viscosity affects viscous force, not buoyancy, plane or effective form drag")
	check(thick.force.dot(linear)<low.force.dot(linear),"Viscosity changes the actually integrated force, not merely a diagnostic counter")
	var movement := Vector3.RIGHT*3.0
	for i in 170:
		movement += solver.evaluate(pose,movement,Vector3.ZERO,MASS,flat,float(i)*DT).force/MASS*DT
	check(movement.x>0.0 and movement.x<2.1 and absf(movement.y)<0.0001,"A board at normal draft coasts down without artificial motion in still water")
	var before_recovery = solver.evaluate(pose,Vector3.ZERO,Vector3.ZERO,MASS,flat,40.0)
	for i in 120:
		solver.evaluate(pose.translated(Vector3.UP*2.0),Vector3(15,-9,0),Vector3(1,2,3),MASS,lip,float(i)*DT)
	var after_recovery = solver.evaluate(pose,Vector3.ZERO,Vector3.ZERO,MASS,flat,40.0)
	check(before_recovery.force.is_equal_approx(after_recovery.force) and before_recovery.torque.is_equal_approx(after_recovery.torque),"Recovery takes the supplied pose and velocities only: no old contacts, energy or constraints survive")
	if "--bench" in OS.get_cmdline_user_args():
		benchmark(pose,4)
		benchmark(pose,6)
	print("water v2 buoyancy: %d checks; %s" % [checks,"PASS" if failures.is_empty() else "FAIL"])
	quit(failures.size())
