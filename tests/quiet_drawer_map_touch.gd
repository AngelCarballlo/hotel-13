extends "res://tests/quiet_drawer_touch.gd"

func press_action(held: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 0
	event.position = game._at(Vector2(game.run.marker("R"))) + game._scene_offset()
	event.pressed = held
	root.push_input(event,true)
