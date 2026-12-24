extends Label
## Optional live practice feedback. Only the current manoeuvre is kept.
## The physics clock drives timing; text layout runs at most ten times/s.
var _mode := &""
var _elapsed := 0.
var _until_refresh := 0.

func _ready() -> void:
	name = "RideReadout"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_theme_font_size_override("font_size", 14)
	add_theme_color_override("font_color", Color("f1f8ed"))
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color("082931de")
	paper.set_corner_radius_all(18)
	add_theme_stylebox_override("normal", paper)
	hide()

func reset() -> void:
	_mode = &""
	_elapsed = 0.
	_until_refresh = 0.
	hide()

func observe(dt: float, state: StringName, velocity: Vector3, covered: bool) -> void:
	if state != &"surf" and state != &"air":
		if _mode != &"": reset()
		return
	var next := &"Aéreo" if state == &"air" else (&"Tubo" if covered else &"Surf")
	if next != _mode:
		_mode = next
		_elapsed = 0.
		_until_refresh = 0.
	_elapsed += dt
	_until_refresh -= dt
	if _until_refresh > 0.: return
	_until_refresh = .1
	var speed := roundi(Vector2(velocity.x,velocity.z).length() * 3.6)
	var detail := String(_mode)
	if _mode != &"Surf": detail += ("  %.1f s" % _elapsed).replace(".", ",")
	text = "%s     ·     %d km/h" % [detail, speed]
	show()
