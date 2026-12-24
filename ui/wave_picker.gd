extends VBoxContainer
## Pause subpage. All touch targets are registered by the shared pause menu.
signal chosen(kind: StringName, side: int)

var _first: Button

func build(menu) -> void:
	name = "WavePicker"
	for item: Array in [[&"tube", "Tubo"], [&"giant", "Serie gigante"]]:
		var label := Label.new()
		label.text = item[1]
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_color", menu.PEARL)
		add_child(label)
		var row := HBoxContainer.new()
		add_child(row)
		for side: int in [-1, 1]:
			var title := "Izquierda" if side < 0 else "Derecha"
			var b: Button = menu.add_action(row, String(item[0]) + title, title, _choose.bind(item[0], side))
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.accessibility_name = label.text + " · " + title
			if _first == null: _first = b
	menu.add_action(self, "Ramp", "Practicar el salto", _choose.bind(&"ramp", 1))
	menu.add_action(self, "Back", "Volver", menu.show_settings.bind(false))
	hide()

func open() -> void:
	show()
	_first.grab_focus()

func _choose(kind: StringName, side: int) -> void:
	chosen.emit(kind, side)
