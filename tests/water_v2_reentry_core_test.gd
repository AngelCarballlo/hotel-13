extends SceneTree

const Hydro := preload("res://water/v2/hydro_core.gd")
const DX := 0.25
const DT := 1.0/120.0

func _initialize() -> void:
	var probe := Hydro.new()
	if not probe.has_method("stage_reentry"):
		printerr("missing momentum transfer from the plunging jet")
		quit(1)
		return
	var cases: Array = []
	for h in [1.2,3.8]:
		var a := _run(h,false,0.0)
		var b := _run(h,true,0.0)
		var c := _run(h,true,1.10)
		cases.append([a,b,c])
	for group in cases:
		var a: Vector4=group[0]
		var b: Vector4=group[1]
		var c: Vector4=group[2]
		print("reentry control / clean / mixed (mass drift, net momentum, perturbation energy, face variation) ",a," ",b," ",c)
		if a.x>1e-5 or b.x>1e-5 or c.x>1e-5 or absf(b.y)>1e-5 or absf(c.y)>1e-5 \
				or b.z<=a.z+5e-5 or c.z-a.z>=0.95*(b.z-a.z) or b.w<0.0003 or c.w>b.w:
			quit(1)
			return
	var dry := Hydro.new()
	var bed := PackedFloat64Array()
	bed.resize(17)
	bed.fill(0.1)
	if not dry.setup(bed,-2.0,DX,DT) or not dry.prepare_step() \
			or dry.stage_reentry(0.0,0.7,3.0,0.02,0.9) or not dry.commit_step() or dry.sample(0.0).z!=0.0:
		quit(1)
		return
	quit(0)

func _run(h:float,jet:bool,nu:float)->Vector4:
	var water := Hydro.new()
	var bed := PackedFloat64Array()
	var flow := PackedFloat64Array()
	bed.resize(257)
	flow.resize(257)
	bed.fill(-h)
	for i in flow.size():
		var z := float(i-128)*DX
		flow[i]=0.10*exp(-z*z/4.0)
	if not water.setup(bed,-32.0,DX,DT,0.0,0.0) or not water.reset(0,PackedFloat64Array(),flow):
		return Vector4(INF,INF,INF,INF)
	var m0:float=bed.size()*DX*water.sample(0.0).z
	var q0:=0.0
	for v in flow:
		q0+=v*h*DX
	for k in 70:
		if not water.prepare_step():
			return Vector4(INF,INF,INF,INF)
		if jet and k<12:
			if not water.stage_reentry(0.10,0.66,4.0,0.0025,nu):
				return Vector4(INF,INF,INF,INF)
		if not water.commit_step():
			return Vector4(INF,INF,INF,INF)
	var mass:=0.0
	var q:=0.0
	var energy:=0.0
	var peak:=0.0
	for i in bed.size():
		var s := water.sample(-32.0+i*DX)
		mass += s.z*DX
		q += s.z*s.y*DX
		energy += (s.z*s.y*s.y + Hydro.GRAVITY*s.x*s.x)*DX*0.5
		peak = maxf(peak,absf(s.x))
	return Vector4(absf(mass-m0),q-q0,energy,peak)
