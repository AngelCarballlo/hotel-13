extends "res://tests/campaign_touch.gd"

func exercise() -> void:
	root.size=Vector2i(320,568)
	game=APP.instantiate()
	game.quiet=true
	game.score.enabled=false
	root.add_child(game)
	await frames(3)
	var shade: Image = game.ART.get_image()
	var tile_origin := Vector2i(48,16) # linen recess in the pixel atlas
	var center := 0.0
	for y in range(6,12):
		for x in range(6,10):
			center+=shade.get_pixelv(tile_origin+Vector2i(x,y)).get_luminance()
	center/=24.0
	var left := shade.get_pixelv(tile_origin+Vector2i(4,8)).get_luminance()
	var right := shade.get_pixelv(tile_origin+Vector2i(11,8)).get_luminance()
	expect(center+.14<minf(left,right),"The shelter tile has a dark opening flanked by curtain fabric, not a closed panel and knob")
	var start: Vector2i = game.run.player
	var entrance := start + Vector2i.UP
	expect(game.run.cell(entrance)=="H" and game.run.walkable(entrance),"The first visible alcove is an open step, not a door prompt")
	await tile(entrance)
	expect(game.run.player==entrance and game.run.hiding() and game.run.nearby()==entrance,"Touching the open recess enters quiet shelter and exposes listening")
	expect(not game.run.visible_watch and not game.run.walkable(entrance,true),"Shelter remains visually and physically protective without muting clues")
	await tile(start)
	expect(game.run.player==start and not game.run.hiding(),"The return step leaves concealment without any special action")
	game.queue_free()
	await frames(2)
	print("Open linen shelter from fresh start: ","PASS" if failures==0 else "FAIL (%d)"%failures)
	quit(failures)
