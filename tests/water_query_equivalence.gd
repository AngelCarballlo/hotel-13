extends SceneTree
## The scalar elevation fast path and repeated section queries must reproduce
## independent authoritative samples, including the previous epoch and wrap.
const Coast = preload("res://water/v2/coastal_state.gd")
const Wave = preload("res://water/v2/plunging_wave.gd")

func _initialize() -> void:
	var coast := Coast.new()
	if not coast.reset(true) or not coast.start_swell():
		quit(1)
		return
	var wave := Wave.new()
	var checks := 0
	for use_plunge in [false,true]:
		coast.plunge = wave if use_plunge else null
		for _step in 3:
			for z in [-110.,-68.01,-68.,-52.,-40.1234,-28.3,-17.,-3.,3.142,14.,15.]:
				for x in [-100.,-72.,-34.571,-33.,.21,29.,72.,100.]:
					if coast.surface_at(x,z)!=coast.face_at(x,z).x:
						printerr("scalar/bulk mismatch at ",Vector2(x,z))
						quit(1)
						return
					checks+=1
			if not coast.step():
				quit(1)
				return
	# Mix epochs, origins, near-identical axes, different packets, and enough
	# moving coordinates to cross a bounded cache's capacity in one session.
	for i in 740:
		var x := -.5 if i%7==0 else i*.09-36.0
		var t := 16.0 if i%9>2 else 15.999999912
		wave.origin = 4.0 if i%5>2 else .3
		var cold := Wave.new()
		cold.origin = wave.origin
		for z in [-61.77,-35.002,-28.6,-17.1,-13.1]:
			var expected := cold.face(x,z,t,.23,-.33)
			var actual := wave.face(x,z,t,.23,-.33)
			if expected!=actual:
				printerr("column reused across changed input: ",[x,z,t])
				quit(1)
				return
			checks+=1
	print("WATER QUERY EQUIVALENCE ",checks," exact samples")
	quit()
