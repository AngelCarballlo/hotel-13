extends SceneTree
## Board selector, automatic resolution mode and the records label in the real pause menu.

var failures: PackedStringArray = []
var boards: Array[StringName] = []

func check(condition: bool, detail: String) -> void:
	if not condition:
		failures.append(detail)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var path := "user://qa-surf-board-%d.cfg" % Time.get_ticks_usec()
	var hud: CanvasLayer = load("res://ui/pause_menu.gd").new(path)
	root.add_child(hud)
	hud.board_selected.connect(func(kind: StringName): boards.append(kind))
	await process_frame
	await process_frame

	check(hud.board == &"shortboard", "default board is the shortboard")
	var stats_label: Label = hud.find_child("Stats", true, false)
	check(stats_label != null and not stats_label.visible, "records label hidden before the first ride")
	hud.set_stats_text("Mejor ola: 12.0 s · 80 m · 7.0 m/s")
	check(stats_label.visible and stats_label.text.begins_with("Mejor"), "records text appears")
	hud.set_stats_text("")
	check(not stats_label.visible, "empty text hides the label")

	var board_button: Button = hud.find_child("Board", true, false)
	check(board_button.text == "Tabla: Shortboard", "button names the current board")
	hud._cycle_board()
	hud._cycle_board()
	hud._cycle_board()
	hud._cycle_board()
	check(boards == [&"longboard", &"fish", &"gun", &"shortboard"], "cycle visits all four boards and wraps: %s" % [boards])
	hud.set_board(&"fish")
	hud.set_board(&"unknown")
	check(hud.board == &"fish", "unknown boards are rejected")
	hud.update_preferences()

	var prefs := ConfigFile.new()
	check(prefs.load(path) == OK and prefs.get_value("surf", "board", "") == "fish", "board persists")
	var again: CanvasLayer = load("res://ui/pause_menu.gd").new(path)
	root.add_child(again)
	await process_frame
	check(again.board == &"fish", "saved board is restored on the next launch")
	again.queue_free()

	# Resolution cycles full -> reduced -> automatic -> full.
	hud.modest = false
	hud.auto_resolution = false
	hud._toggle_graphics()
	check(hud.modest and not hud.auto_resolution and is_equal_approx(root.scaling_3d_scale, 0.72), "first tap: reduced")
	hud._toggle_graphics()
	check(hud.auto_resolution and not hud.modest, "second tap: automatic")
	check(is_equal_approx(root.scaling_3d_scale, hud.adaptive.scale), "automatic starts from the adaptive scale")
	check(hud.find_child("Resolution", true, false).text.ends_with("automática"), "label says automatic")
	for i in 60:
		hud._process(1.0 / 20.0)
	check(root.scaling_3d_scale < 0.85, "slow frames lower the live viewport scale")
	hud._toggle_graphics()
	check(not hud.auto_resolution and not hud.modest and is_equal_approx(root.scaling_3d_scale, 1.0), "third tap: back to full")
	var before: float = root.scaling_3d_scale
	for i in 60:
		hud._process(1.0 / 20.0)
	check(is_equal_approx(root.scaling_3d_scale, before), "manual modes ignore frame times")

	if failures.is_empty():
		print("pause_board_resolution: ok")
	else:
		for f in failures: printerr("FAIL: ", f)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	quit(0 if failures.is_empty() else 1)
