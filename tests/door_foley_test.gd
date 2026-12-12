extends SceneTree

var failures := 0

func expect(ok:bool,why:String) -> void:
	if not ok:
		failures+=1
		printerr("FAIL: ",why)

func peak(clip: AudioStreamWAV) -> float:
	var p:=0
	var data:=clip.data
	for i in range(0,data.size(),2):
		p=maxi(p,absi(data.decode_s16(i)))
	return p/32768.0

func _initialize() -> void:
	if not ResourceLoader.exists("res://escape/door_foley.gd"):
		printerr("FAIL: the quick, careful and shut door have no different sound")
		quit(1)
		return
	var f=load("res://escape/door_foley.gd")
	var quick:AudioStreamWAV=f.clip("door")
	var ease:AudioStreamWAV=f.clip("eased_door")
	var shut:AudioStreamWAV=f.clip("door_close")
	expect(quick.data!=ease.data and quick.data!=shut.data and shut.data!=ease.data,"Each latch makes a distinguishable sound")
	expect(peak(quick)>.22 and peak(quick)<.82,"Opening fast has a presence without clipping")
	expect(peak(ease)>.06 and peak(ease)<peak(quick)*.66,"Careful opening is deliberately softer")
	expect(absf(quick.data.decode_s16(0))<15 and absf(quick.data.decode_s16(quick.data.size()-2))<15,"No spurious start/end PCM click")
	expect(quick.get_length()<.35 and ease.get_length()<.35 and shut.get_length()<.35,"Feedback doesn't cover multiple patrol beats")
	print("Original door Foley mix: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
