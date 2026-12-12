extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var typography:Dictionary = game.get_script().get_script_constant_map()
	var projected_scale := minf(320.0/390.0,568.0/844.0)
	var label: int = typography.get("ACTION_LABEL_FONT",13)
	var hint: int = typography.get("ACTION_HINT_FONT",11)
	var label_base: float = typography.get("ACTION_LABEL_BASELINE",809.0)
	var hint_base: float = typography.get("ACTION_HINT_BASELINE",827.0)
	var face: Font = game.portraits
	expect(projected_scale*hint>=10.5,"The only quiet-gesture instruction should clear roughly ten CSS pixels in the compact portrait")
	expect(hint_base+face.get_descent(hint)<837.0 and label_base+face.get_descent(label)<hint_base-face.get_ascent(hint),"The larger instruction fits above the bottom and below the action label")
	for words: String in ["Mantén: sin ruido","Mantén: dar cuerda","Abrir habitación","Relé rápido · ruido"]:
		var size_ := hint if words.begins_with("Mantén") else label
		var text_width := face.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,size_).x
		expect(game.ENTER.x+text_width*.5<387 and game.ENTER.x-text_width*.5>185,"Compact label remains inside the action lane: "+words)
	game.queue_free()
	await frames(2)
	print("Compact action typography: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
