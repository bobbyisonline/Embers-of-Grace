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

	var panel := MenuStyle.panel(40)
	panel.custom_minimum_size.x = 620
	center.add_child(panel)

	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 20)
	panel.add_child(rows)

	rows.add_child(MenuStyle.heading("Settings"))
	rows.add_child(MenuStyle.rule())

	var settings := SettingsPanel.new()
	rows.add_child(settings)
	_settings = settings

	var hint := MenuStyle.label("O or Esc to close", 15, MenuStyle.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
