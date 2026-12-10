extends CanvasLayer
class_name SoundPanel

## Volume sliders, opened and closed with O. The game pauses while it's open.

var _root: Control
var _first_slider: HSlider

func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.visible = false

func _build() -> void:
	_root = ColorRect.new()
	_root.color = Color(0, 0, 0, 0.55)
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.055, 0.05, 0.97)
	style.border_color = Color(0.72, 0.55, 0.28)
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(32)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 20)
	panel.add_child(rows)

	var title := Label.new()
	title.text = "Sound"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", Fonts.serif())
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.95, 0.78, 0.45))
	rows.add_child(title)

	for bus in ["Music", "Voice"]:
		var slider := _add_row(rows, bus)
		if _first_slider == null:
			_first_slider = slider

	var hint := Label.new()
	hint.text = "O or Esc to close"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	rows.add_child(hint)

func _add_row(rows: VBoxContainer, bus: String) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	rows.add_child(row)
	var label := Label.new()
	label.text = bus
	label.custom_minimum_size.x = 80
	label.add_theme_font_size_override("font_size", 22)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = Sound.get_volume(bus)
	slider.custom_minimum_size = Vector2(300, 32)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number := Label.new()
	number.custom_minimum_size.x = 64
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.add_theme_font_size_override("font_size", 20)
	number.text = "%d%%" % roundi(slider.value * 100)
	row.add_child(number)
	slider.value_changed.connect(func(v: float):
		Sound.set_volume(bus, v)
		number.text = "%d%%" % roundi(v * 100))
	return slider

func _toggle() -> void:
	_root.visible = not _root.visible
	get_tree().paused = _root.visible
	if _root.visible:
		_first_slider.grab_focus()
	else:
		get_viewport().gui_release_focus()
		Sound.save_settings()

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var o_key: bool = event.physical_keycode == KEY_O
	if o_key or (_root.visible and event.is_action("cancel")):
		get_viewport().set_input_as_handled()
		_toggle()
