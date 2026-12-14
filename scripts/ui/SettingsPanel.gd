extends VBoxContainer
class_name SettingsPanel

## Settings rows: volumes, text speed, fullscreen, battle scenes. Used by the title screen, the
## in-game menu and the O key. Changes apply at once and are remembered.

var first_control: Control

func _ready() -> void:
	add_theme_constant_override("separation", 18)
	_slider_row("Music", Sound.get_volume("Music"), 0.0, 1.0, 0.05,
		func(v): Sound.set_volume("Music", v), func(v): return "%d%%" % roundi(v * 100))
	_slider_row("Voices", Sound.get_volume("Voice"), 0.0, 1.0, 0.05,
		func(v): Sound.set_volume("Voice", v), func(v): return "%d%%" % roundi(v * 100))
	_slider_row("Text speed", GameState.text_speed, 0.5, 3.0, 0.25,
		func(v): GameState.set_text_speed(v), func(v): return "%.2fx" % v)

	var row := _row("Fullscreen")
	var toggle := MenuStyle.button("Yes" if GameState.fullscreen else "No", 21)
	toggle.pressed.connect(func():
		GameState.set_fullscreen(not GameState.fullscreen)
		toggle.text = "Yes" if GameState.fullscreen else "No")
	row.add_child(toggle)

	row = _row("Battle scenes")
	var scenes := MenuStyle.button("On" if GameState.battle_scenes else "Off", 21)
	scenes.pressed.connect(func():
		GameState.set_battle_scenes(not GameState.battle_scenes)
		scenes.text = "On" if GameState.battle_scenes else "Off")
	row.add_child(scenes)

## Remember volumes (called when the panel closes)
static func commit() -> void:
	Sound.save_settings()

func _row(text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	add_child(row)
	var label := MenuStyle.label(text, 21, MenuStyle.TEXT, true)
	label.custom_minimum_size.x = 150
	row.add_child(label)
	return row

func _slider_row(text: String, value: float, lo: float, hi: float, step: float, on_change: Callable, fmt: Callable) -> void:
	var row := _row(text)
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(300, 30)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number := MenuStyle.label(fmt.call(value), 19, MenuStyle.MUTED)
	number.custom_minimum_size.x = 64
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	slider.value_changed.connect(func(v: float):
		on_change.call(v)
		number.text = fmt.call(v))
	if first_control == null:
		first_control = slider
