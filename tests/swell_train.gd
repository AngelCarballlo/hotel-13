extends SceneTree
# Measure moving crest and adjacent trough at their lineup, not at a fixed
# world point after a shoaling giant has already closed in shallower water.
const Swell := preload("res://water/v2/plunging_wave.gd")
func _initialize() -> void:
	var ok := true
	for hz: int in [30,60]:
		var w:=Swell.new()
		w.origin=23.5 if hz==30 else 0.
		var heights:Array[float]=[]
		var times:Array[float]=[]
		var checked:Dictionary={}
		var worst_speed:=0.0
		var previous:=PackedFloat64Array()
		previous.resize(98)
		for frame in range(200*hz):
			var t:=float(frame)/hz
			var id:=w.packet_id(0,t+w.origin)
			var c:=w.crest(0,t+w.origin)
			var lineup:=-25.0 if id==0 else -43.0
			if id>=0 and not checked.has(id) and c>=lineup and c<lineup+1.:
				checked[id]=true
				var hi:=-INF
				var lo:=INF
				for j in range(-9,69):
					var h:=w.face(0,c+j*.5,t+w.origin,0.,0.).x
					if j<=9: hi=maxf(hi,h)
					else: lo=minf(lo,h)
				times.append(t)
				heights.append(hi-lo)
			for i in previous.size():
				var h0:=w.face(0,-107.0+i,t+w.origin,0.,0.).x
				if frame: worst_speed=maxf(worst_speed,absf(h0-previous[i])*hz)
				previous[i]=h0
		var giants:=0
		var ordinary:=0
		var sum:=0.0
		var gap:=0.0
		for i in range(1,heights.size()):
			if i>1: gap=maxf(gap,times[i]-times[i-1])
			if heights[i]>20.0:
				giants+=1
				ok=ok and heights[i]<=30.
			else:
				ordinary+=1
				sum+=heights[i]
				ok=ok and heights[i]>9.0 and heights[i]<13.0
		var mean:=sum/maxi(ordinary,1)
		var whole_mean:float=(heights.reduce(func(a,b):return a+b,0.)-heights[0])/maxi(heights.size()-1,1)
		print("HZ ",hz," crest-trough heights at lineup ",heights," ordinary mean ",mean," including giant mean ",whole_mean," giants ",giants," longest train interval ",gap," max dH/dt ",worst_speed)
		ok=ok and heights.size()>=12 and heights[0]<6 and heights[0]>4 and whole_mean>=10.0 and whole_mean<=12.0 and giants==2 and ordinary>=9 and mean>=10 and mean<=12 and gap<11. and worst_speed<26.
	quit(0 if ok else 1)
