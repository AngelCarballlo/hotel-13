extends SceneTree
# Full-precision committed and previous state, plus contact samples, at every
# tick. Capture before/after on the same Godot build and compare TRACE lines.
const Hydro := preload("res://water/v2/hydro_core.gd")
const DX := 0.25
const Z0 := -28.0
const TICKS := 384

func _initialize() -> void:
	var trace := HashingContext.new()
	trace.start(HashingContext.HASH_SHA256)
	var failures := 0
	for mode in 5:
		var hydro := Hydro.new()
		var bed := PackedFloat64Array()
		for i in 177:
			var z := Z0 + i * DX
			bed.append(z * (0.13 if z < 0.0 else 0.06) + 0.22 * exp(-pow((z + 11.0) / 3.0, 2.0)))
		if not hydro.setup(bed, Z0, DX) or not hydro.reset(0.13):
			quit(2)
			return
		var reached := false
		for i in TICKS:
			var eta := NAN if mode == 0 else 0.3 + 0.24 * sin(i * 0.05)
			var u := 2.5 * sin(i * 0.06) if mode != 0 else 0.0
			if mode == 3 and i == 30:
				# This case requires CFL subdivision, but stays inside its cap.
				u = 65.0
			if mode == 4 and i == 30:
				# The entire tick cannot be safely completed even at the cap.
				u = 15000.0
			var accepted := hydro.prepare_step(eta, u)
			var staged := false
			if accepted and mode == 2 and i % 16 == 0:
				staged = hydro.stage_reentry(-14.21, 1.1, 2.6, 0.048, 0.038, 3.2)
				reached = reached or staged
			if accepted and i == 93:
				hydro.discard_step()
			elif accepted and not hydro.commit_step():
				failures += 1
			failures += int(accepted != (mode != 4 or i != 30))
			var header := PackedInt64Array([mode, i, int(accepted), int(staged), hydro.tick_count()])
			trace.update(header.to_byte_array())
			trace.update(hydro._h.to_byte_array())
			trace.update(hydro._q.to_byte_array())
			trace.update(hydro._prev_h.to_byte_array())
			trace.update(hydro._prev_q.to_byte_array())
			var samples := PackedFloat32Array()
			for z: float in [-27.911, -15.055, -3.09, 1.543, 8.999, 13.04]:
				var s := hydro.sample(z)
				samples.append_array(PackedFloat32Array([s.x, s.y, s.z, s.w]))
			trace.update(samples.to_byte_array())
		if mode == 2 and not reached:
			failures += 1
	var hash := trace.finish().hex_encode()
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and hash != args[0]:
		printerr("TRACE mismatch: expected ", args[0])
		failures += 1
	print("TRACE: ", hash, " failures=", failures)
	quit(1 if failures else 0)
