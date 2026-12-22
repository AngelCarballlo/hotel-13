extends SceneTree
## The HUD must be drawn at its final pixel size: one canvas unit = one CSS pixel
## (times dp), whatever the window shape. Pure maths; the layout itself needs a window.

const Pause := preload("res://ui/pause_menu.gd")
var failures: PackedStringArray = []
const BASE := Vector2(1280, 720)

func check(ok: bool, detail: String) -> void:
	if not ok: failures.append(detail)

## What Godot does under canvas_items + expand: visible width = window / (stretch * factor).
func units_wide(window: Vector2, factor: float) -> float:
	return window.x / (minf(window.x / BASE.x, window.y / BASE.y) * factor)

func _initialize() -> void:
	# Phone held upright, 3x device pixel ratio: 390 CSS px wide.
	var phone := Vector2(1170, 2532)
	var f := Pause.ui_scale_factor(phone, BASE, 3.0)
	check(absf(units_wide(phone, f) - 390.0) < 0.01, "upright phone: 390 canvas units wide, got %f" % units_wide(phone, f))
	# Phone in landscape, 3x.
	var wide := Vector2(2532, 1170)
	check(absf(units_wide(wide, Pause.ui_scale_factor(wide, BASE, 3.0)) - 844.0) < 0.01, "landscape phone: 844 units wide")
	# Desktop 1280x720 at 1x is the design size: nothing to change.
	check(is_equal_approx(Pause.ui_scale_factor(Vector2(1280, 720), BASE, 1.0), 1.0), "design size keeps factor 1")
	# Native phone with dp 2.625: a unit is a dp, i.e. 2.625 px.
	var native := Vector2(1080, 2400)
	check(absf(native.x / units_wide(native, Pause.ui_scale_factor(native, BASE, 2.625)) - 2.625) < 0.001, "native dp scaling")
	# Degenerate input is refused instead of dividing by zero.
	check(Pause.ui_scale_factor(Vector2.ZERO, BASE, 1.0) == 0.0, "zero window")
	check(Pause.ui_scale_factor(phone, Vector2.ZERO, 1.0) == 0.0, "zero base")
	check(Pause.ui_scale_factor(phone, BASE, 0.0) == 0.0, "zero unit")
	check(Pause.ui_scale_factor(Vector2(100, 100000), BASE, 50.0) <= 8.0, "factor is clamped high")
	check(Pause.ui_scale_factor(Vector2(100000, 100), BASE, 0.001) >= 0.25, "factor is clamped low")
	if failures.is_empty():
		print("ui_scale: ok")
		quit(0)
	else:
		for m in failures: printerr("FAIL: ", m)
		quit(1)
