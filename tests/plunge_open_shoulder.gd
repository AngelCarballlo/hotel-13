extends SceneTree
# Compare the same travelling crest at the same cross-shore station.
# The bank may amplify a breaker; it must not build the same wall across the bay.
const Plunge := preload("res://water/v2/plunging_wave.gd")

func _initialize() -> void:
	var swell := Plunge.new()
	var ok := true
	var core := metrics(swell, 0.0)
	print("central peak / max front slope: ", core)
	for x in [-42.0, 27.0, 40.0]:
		var shoulder := metrics(swell, x)
		print("shoulder x=", x, " peak/slope: ", shoulder)
		ok = ok and shoulder.x < .78*core.x and shoulder.y < .65*core.y
	# The set must continue beyond the breaking section as traversable swell.
	ok = ok and core.x > 4.0 and core.y > 1.0 and metrics(swell, 40.0).x > .25
	# A merely tilted straight front cancels in this symmetric measurement.
	var t := 10.0
	var bow := swell.crest(0,t) - .5*(swell.crest(-22,t)+swell.crest(22,t))
	print("central crest lead over shoulder chord: ", bow)
	ok = ok and bow > 1.5
	var outer_inside := metrics(swell, -55.0, -15.0).x
	print("unbroken outer swell after the central break: ", outer_inside)
	ok = ok and outer_inside > .7
	quit(0 if ok else 1)

func metrics(w: Plunge, x: float, z: float = -25.0) -> Vector2:
	var crest_at_zero := w.crest(x,0.)
	var t := fposmod(z - crest_at_zero, w.OPENING_SPACING)/w.SPEED
	var peak := w.face(x,z,t,0,0).x
	var prev := peak
	var steepest := 0.0
	for k in range(1,33):
		var h := w.face(x,z + k*.25,t,0,0).x
		steepest = maxf(steepest, (prev-h)/.25)
		prev = h
	return Vector2(peak, steepest)
