extends SceneTree
const Rider := preload("res://prototype/analytic_surf_controller.gd")
const Field := preload("res://water/v3/wave_field.gd")
const Bed := preload("res://water/v2/coast_bed.gd")
func _initialize(): run.call_deferred()

func run():
	var failed := false
	for hz: int in [30,60]:
		for delay:float in [0.,1.5,3.,5.,8.,10.,15.,25.]:
			var r=Rider.new()
			r.set_ground_height(Bed.height)
			r.set_wave_field(Field.new())
			r.easy_handling=true
			r.position=Vector3(0.,Bed.height(0.,20.5),20.5)
			r.begin_pointer(1,Vector2(320,300),Vector2(640,480))
			r.drag_pointer(1,Vector2(320,140))
			var first:=INF
			var barrel:=0.
			var jump:=0
			var landed:=0
			var first_tube:=false
			var next_tube:=false
			var wipe:=0
			var low:=INF
			var peak:=0.
			for i in 26*hz:
				var t:=float(i)/hz
				var old=r.state
				r.advance(1./hz,t+delay)
				if r.state==&"surf":
					first=minf(first,t)
					var speed:=Vector2(r.velocity.x,r.velocity.z).length()
					if t>8.: low=minf(low,speed)
					peak=maxf(peak,speed)
					if r.under_lip:
						barrel+=1./hz
						if t<12.: first_tube=true
						if t>15.: next_tube=true
					if old==&"air": landed+=1
				if old!=r.state and r.state==&"air": jump+=1
				if old!=r.state and r.state==&"wipeout": wipe+=1
			print("entry ",hz," ",delay," first %.1f tube %.1f jumps %d falls %d low %.1f high %.1f z %.1f"%[first,barrel,jump,wipe,low,peak,r.position.z])
			if first>6. or barrel<.15 or jump<1 or landed<1 or peak<13.:
				push_error("Missed natural ride, tube or takeoff")
				failed=true
			if delay==0. and (not first_tube or not next_tube or low<7.):
				push_error("Did not link waves from the beach")
				failed=true
			r.free()
	quit(1 if failed else 0)
