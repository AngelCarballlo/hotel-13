extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	root.add_child(game)
	await frames(3)
	var r=game.run
	r.player=Vector2i(5,4)
	r.enemy=Vector2i(9,2)
	r.enemy_clock=2.0
	r.doors[Vector2i(6,2)]=true
	await tap(game._pad_point(Vector2i.UP))
	expect(r.player==Vector2i(5,3), "One press moves one tile")
	var step:=Vector2i(8,2)
	expect(r.watcher_echo(step)==Vector2i(5,2), "Heard through opening above, not guard on right")
	if game.has_method("_watcher_step_clip"):
		var centered: AudioStreamWAV=game._watcher_step_clip(Vector2i(5,2))
		var left: AudioStreamWAV=game._watcher_step_clip(Vector2i(4,3))
		var right: AudioStreamWAV=game._watcher_step_clip(Vector2i(6,3))
		expect(not centered.stereo, "An opening straight ahead is centered")
		expect(left.stereo and right.stereo, "Side openings use both stereo channels")
		var sample := 50
		var strong := centered.data.decode_s16(sample*2)
		expect(absi(strong)>100 and left.data.decode_s16(sample*4)==strong and right.data.decode_s16(sample*4+2)==strong, "Near channel keeps the original waveform and level")
		var opposite := left.data.decode_s16(sample*4+2)
		expect(opposite==right.data.decode_s16(sample*4) and absf(float(opposite)/strong)>.40 and absf(float(opposite)/strong)<.65, "Opposite ear lower, mirrored and not silent")
		expect(is_equal_approx(left.get_length(),centered.get_length()), "No new duration or timing tell")
	else:
		expect(false, "All genuine footsteps are centered regardless of their opening")
	r.heard_target=step
	r.noise_time=1.5
	r.enemy_clock=.015
	game.quiet=true
	await frames(6)
	expect(r.enemy==step and game.echo_cell==Vector2i(5,2) and game.echo_for>0.0, "Muted clue points to the same opening, never the guard cell")
	expect(game.chime.stream==null, "Mute emits no sample")
	r.enemy=Vector2i(9,2)
	r.enemy_clock=2.0
	await frames(2)
	r.heard_target=step
	r.enemy_clock=.015
	game.audio_ready=true
	game.quiet=false
	await frames(6)
	expect(game.echo_cell==Vector2i(5,2) and game.chime.stream is AudioStreamWAV and not game.chime.stream.stereo, "Real playback chooses centered sound for the upward mouth even though the guard is right")
	game.queue_free()
	await frames(3)
	print("Watcher stereo and mute parity: ", "PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
