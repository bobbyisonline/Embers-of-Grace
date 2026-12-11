extends CanvasLayer
class_name SoundPanel

## Settings (volumes, text speed, fullscreen), opened and closed with O. The game pauses while it's open.

var _root: Control
var _settings: SettingsPanel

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
	title.text = "Settings"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", Fonts.serif())
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.95, 0.78, 0.45))
	rows.add_child(title)

	var settings := SettingsPanel.new()
	rows.add_child(settings)
	_settings = settings

	var hint := Label.new()
	hint.text = "O or Esc to close"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	rows.add_child(hint)

func _toggle() -> void:
	_root.visible = not _root.visible
	get_tree().paused = _root.visible
	if _root.visible:
		# Rebuild, so it shows changes made from the other settings pages
		var fresh := SettingsPanel.new()
		_settings.add_sibling(fresh)
		_settings.queue_free()
		_settings = fresh
		_settings.first_control.grab_focus()
	else:
		get_viewport().gui_release_focus()
		SettingsPanel.commit()

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	# The in-game menu has its own settings page
	if GameMenu.is_open():
		return
	var o_key: bool = event.physical_keycode == KEY_O
	if o_key or (_root.visible and event.is_action("cancel")):
		get_viewport().set_input_as_handled()
		_toggle()
