extends PanelContainer
## Contextual, non-interactive prompts. Only completed displays (or demonstrated
## gestures) persist, so falling just as a hint appears doesn't cost the player it.

enum Tip { MOVE, CROUCH, JUMP }
const COPY := [
	"Arrastra hacia el mar. Gira en diagonal para coger la ola.",
	"Gira a los lados; arriba acelera, abajo frena.",
	"Sube la ola con velocidad y la cresta te lanza. En el aire, gira a fondo.",
]
const DISPLAY_SECONDS := 3.8
const PREF_KEY := "first_ride_hints"

var _label := Label.new()
var _path: String
var _seen := 0
var _active := -1
var _shown := 0.0
var _surf_time := 0.0


func _init(path: String) -> void:
	_path = path


func _ready() -> void:
	name = "FirstRideHints"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	var tile := StyleBoxFlat.new()
	tile.bg_color = Color(0.034, 0.115, 0.13, 0.94)
	tile.set_corner_radius_all(10)
	tile.content_margin_left = 12.0
	tile.content_margin_right = 12.0
	tile.content_margin_top = 8.0
	tile.content_margin_bottom = 8.0
	add_theme_stylebox_override("panel", tile)
	_label.name = "Copy"
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_color", Color("f6f3e8"))
	add_child(_label)
	hide()
	var prefs := ConfigFile.new()
	if prefs.load(_path) == OK:
		var value: Variant = prefs.get_value("surf", PREF_KEY, 0)
		if typeof(value) == TYPE_INT:
			_seen = int(value) & 7


func place(width: float, top: float) -> void:
	var w := minf(350.0, maxf(1.0, width - 32.0))
	position = Vector2((width - w) * 0.5, 56.0 + top)
	_label.size.x = maxf(1.0, w - 24.0)
	size = Vector2(w, 0.0)


func observe(dt: float, state: StringName, crouching: bool) -> void:
	if _seen == 7:
		return
	_surf_time = _surf_time + dt if state == &"surf" else 0.0
	var next := -1
	if state == &"walk" or state == &"swim":
		if not _was_seen(Tip.MOVE):
			next = Tip.MOVE
	elif state == &"surf":
		if crouching or (_was_seen(Tip.CROUCH) and not _was_seen(Tip.JUMP)):
			if not _was_seen(Tip.CROUCH):
				_complete(Tip.CROUCH)
			if not _was_seen(Tip.JUMP):
				next = Tip.JUMP
		elif _active == Tip.JUMP and not _was_seen(Tip.JUMP):
			next = Tip.JUMP
		elif _surf_time >= 0.6 and not _was_seen(Tip.CROUCH):
			next = Tip.CROUCH
	elif state == &"air" and _active == Tip.JUMP:
		_complete(Tip.JUMP)
	if next != _active:
		_active = next
		_shown = 0.0
		if next >= 0:
			_label.text = COPY[next]
			size.y = 0.0
	visible = next >= 0
	if not visible:
		return
	_shown += dt
	if _shown >= DISPLAY_SECONDS:
		_complete(next)
		_active = -1
		hide()


func suspend(paused: bool) -> void:
	visible = not paused and _active >= 0


func reset() -> void:
	_seen = 0
	_active = -1
	_shown = 0.0
	_surf_time = 0.0
	hide()
	_save()


func _was_seen(tip: int) -> bool:
	return (_seen & (1 << tip)) != 0


func _complete(tip: int) -> void:
	_seen |= 1 << tip
	_save()


func _save() -> void:
	var prefs := ConfigFile.new()
	prefs.load(_path)
	prefs.set_value("surf", PREF_KEY, _seen)
	prefs.save(_path)
