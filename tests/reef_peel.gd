extends SceneTree
# Read the actual traversable/rendered jet. A slanted front also has a
# moving lip, but it does not open at the centre and peel both ways.
const Wave:=preload("res://water/v2/plunging_wave.gd")
const Sheet:=preload("res://water/v2/breaker.gd")
var wave:=Wave.new()
var clock:=0.

func sea(x:float,z:float)->float:
	return wave.face(x,z,clock,0.,0.).x

func _initialize()->void:
	wave.whole_sea=true
	wave.origin=-14.75
	var sheet:=Sheet.new()
	sheet.plunge=wave
	sheet.configure(func(x,z):return Vector4(sea(x,z),0,18,-18), Callable(),-36.,21.,1.)
	sheet.set_surface_sampler(sea)
	sheet.set_bed_sampler(func(_x,_z):return -18.)
	var opened:={}
	var impacts:={}
	var lateral:={}
	var free_ribs:=0
	var widest_rib:=0.0
	for i in range(90,261):
		clock=i/30.
		sheet.advance(1./30.,clock)
		for s in sheet._sections:
			if s.x not in [-17.,-7.,3.] or s.strength<.15:continue
			var key:=int(s.x)
			var furthest:float=s.z
			for j in range(6,sheet.STRIDE):
				var v:Vector3=s.inner[j]
				if v.y<sea(s.x,v.z)+.30:continue
				# On the rising half of the detached roof, the crown has
				# normal sheet thickness, not an extra metre of solid wedge.
				if s.strength>=.68 and j>=9 and j<sheet.PARTS-1 and v.y-sea(s.x,v.z)>1. and v.y>s.inner[j-1].y and s.inner[j+1].y>v.y:
					free_ribs+=1
					widest_rib=maxf(widest_rib,v.distance_to(s.outer[j]))
				furthest=maxf(furthest,v.z)
				if furthest-v.z>.08 and not opened.has(key):
					opened[key]=clock
					lateral[key]=s.velocities[j].x
			if s.touched and not impacts.has(key):impacts[key]=clock
	sheet.free()
	var ok:=opened.size()==3 and impacts.size()==3 and free_ribs>100 and widest_rib>.2 and widest_rib<.75
	if ok:
		for side in [-17,3]:
			var delay:float=opened[side]-opened[-7]
			ok=ok and delay>.5 and delay<2. and impacts[side]>opened[side]
		ok=ok and lateral[-17]<-.25 and lateral[3]>.25
	print("A-FRAME opens ",opened,"; touchdown ",impacts,"; lip flow ",lateral)
	quit(0 if ok else 1)
