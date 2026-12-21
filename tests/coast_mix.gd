extends SceneTree
# Optional fixture. godot --headless -s res://tests/coast_mix.gd -- --record-coast /tmp/strand.wav
# Records the actual Godot master mix across walk, surf, tube, immersion and mute.
var sink: AudioEffectRecord
var sound: Node
func _initialize():
	call_deferred("go")
func go():
	var args:=OS.get_cmdline_user_args()
	var at:=args.find("--record-coast")
	if at<0 or at+1>=args.size():
		print("coast mix capture skipped (pass -- --record-coast <path.wav> to record)")
		quit()
		return
	sink=AudioEffectRecord.new()
	sink.format=AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0,sink)
	sound=load("res://coast/surf_audio.gd").new()
	root.add_child(sound)
	await create_timer(.14).timeout
	sink.set_recording_active(true)
	var start:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-start < 10300:
		var t:float=(Time.get_ticks_msec()-start)*.001
		if t>.36:
			sound.start()
		var s:=&"walk"
		var speed:=3.3
		var nm:=0.
		var z:=4.
		if t>=2.7: s=&"surf";speed=8.3;z=-12.
		if t>=5.0: nm=.97;z=-29.
		if t>=7.0: s=&"wipeout";speed=5.0
		if t>=8.22: s=&"surf";speed=7.8;nm=.12
		if t>=9.3: sound.set_muted(true)
		sound.set_motion_context(Vector3(0,0,z),.4,0.)
		sound.advance(1./60.,s,speed,nm)
		await create_timer(1./60.).timeout
	sink.set_recording_active(false)
	var recording:AudioStreamWAV=sink.get_recording()
	var err:=recording.save_to_wav(args[at+1])
	for p in sound.find_children("*","AudioStreamPlayer",true,false):p.stop()
	await create_timer(.30).timeout
	AudioServer.remove_bus_effect(0,0)
	sound.queue_free()
	await process_frame
	print("MIX: ", recording.get_length()," seconds, err=",err)
	quit()
