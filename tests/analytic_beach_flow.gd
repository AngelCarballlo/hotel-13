extends SceneTree
# Real steering in wall-clock seconds: no teleport, field-driven input, or
# summing disjoint fragments. A completed ride ends on a moving, dry board.
const Rider := preload("res://prototype/analytic_surf_controller.gd")
const Field := preload("res://water/v3/wave_field.gd")
const Bed := preload("res://water/v2/coast_bed.gd")
func _initialize(): run.call_deferred()

func route(hz:int,phase:float,side:int)->Dictionary:
	var r=Rider.new()
	var f=Field.new()
	r.set_ground_height(Bed.height);r.set_wave_field(f);r.easy_handling=true
	r.position=Vector3(0.,Bed.height(0.,20.5),20.5)
	var origin:=Vector2(320,300)
	r.begin_pointer(1,origin,Vector2(640,480))
	var aim:=Vector2.UP
	var launched:=0
	var landed:=0
	var first:=INF
	var streak:=0.
	var longest:=0.
	var exits:=0
	var early:=0.
	var prior:=0
	var distinct:={}
	var dt:=1./hz
	for i in 60*hz:
		var t:=phase+i*dt
		if r.state==&"swim":aim=Vector2(side*.65,-.75)
		r.drag_pointer(1,origin+aim*150.)
		var old=r.state
		r.advance(dt,t)
		var surfing:bool=r.state==&"surf"
		if surfing: first=minf(first,i*dt)
		if r.state==&"air" and old!=r.state: launched+=1
		if old==&"air" and surfing: landed+=1
		var p:Vector3=r.position
		var chest:=p+Vector3.UP*.8
		var id:int=f._id(p.x,p.z,t)
		var inside:bool=surfing and f.tube_amount(chest,t)>.04 and not f.shell_contact(chest,t,.10)
		if not inside or id!=prior:
			if streak>=3. and surfing and Vector2(r.velocity.x,r.velocity.z).length()>3.:
				exits+=1
			streak=0.
		if inside:
			distinct[id]=true
			streak+=dt
			longest=maxf(longest,streak)
			if i*dt<15.: early=maxf(early,streak)
		prior=id
	r.free()
	return {"best":longest,"early":early,"first":first,"sets":distinct.size(),"exits":exits,"air":launched,"landed":landed}

func run():
	var good:=true
	for hz:int in [30,60]:
		for side:int in [-1,1]:
			var rides:=0
			var aerials:=0
			var first_sets:=0
			var exits:=0
			var best:=0.
			for phase:float in [0.,1.5,3.,5.,8.,10.,15.,25.]:
				var s:=route(hz,phase,side)
				good=good and s.first<7. and s.sets>=2
				if s.best>=4.:rides+=1
				if s.early>=4.:first_sets+=1
				exits+=s.exits
				aerials+=s.landed
				best=maxf(best,s.best)
			print("Beach ",hz,"Hz side=",side,": ",rides,"/8 with >=4s continuous; ",exits," clean exits, ", first_sets," immediate rides, ",aerials," landed aerials; best ",snappedf(best,.01),"s")
			good=good and rides>=6 and first_sets>=4 and best>=10. and exits>=12 and aerials>0
	quit(0 if good else 1)
