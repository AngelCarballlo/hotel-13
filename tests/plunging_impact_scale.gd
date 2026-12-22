extends SceneTree
# Same x/z and incoming horizontal speed: isolate the measured fall at touchdown.
# Inputs bracket compact centre-section contacts from ordinary and large sets.
const BANK := preload("res://water/v2/impact_foam.gd")
const SOUND := preload("res://coast/surf_audio.gd")
const AT := Vector3(0,0,-18)
const DT := 1.0/30.0
class StillWater:
	func face_at(_x:float, _z:float) -> Vector4: return Vector4.ZERO

func _initialize(): call_deferred("_run")

func contact(down:float, impulse:float) -> Vector3:
	var water:=StillWater.new()
	var foam:=BANK.new()
	var sound:=SOUND.new()
	root.add_child(sound)
	sound.start()
	sound.set_motion_context(AT)
	for t in 120: sound.advance(DT,&"swim",0.,0.)
	var dry:float=sound._gains[1]
	var v:=Vector3(0.,-down,5.)
	foam.deposit(AT,v,.70,impulse,.80)
	sound.break_reentry(AT,v,.70,impulse,.80)
	for t in 30:
		foam.step(DT,water)
		sound.advance(DT,&"swim",0.,0.)
	var area:=foam.pixels.size()-foam.pixels.count(0)
	var residual:float=sound._gains[1]-dry
	for player in sound.find_children("*","AudioStreamPlayer",true,false): player.stop()
	sound.queue_free()
	return Vector3(area,residual,foam.parcels.size())

func _run():
	var regular:=contact(8.47,242.)
	var plunge:=contact(10.49,232.)
	var quiet:=contact(10.49,0.)
	print("ordinary / giant [wet texels, one-second acoustic tail, parcels]: ",regular," / ",plunge,"; no impulse ",quiet)
	var ok:=plunge.x >= regular.x*1.22 and plunge.y > regular.y*1.16
	ok=ok and plunge.z==1. and regular.z==1. and quiet.x==0. and quiet.y<.001
	await create_timer(.30).timeout
	quit(0 if ok else 1)
