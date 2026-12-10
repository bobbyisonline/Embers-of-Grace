extends Control

## Title screen.

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Sound.play_music("embers")

	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.035, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	add_child(Embers.create(get_viewport_rect().size))

	var title := _label("Embers of Grace", 88, Color(0.98, 0.66, 0.3))
	title.position = Vector2(0, 190)
	title.size.y = 120
	title.add_theme_font_override("font", Fonts.serif())
	title.add_theme_color_override("font_shadow_color", Color(0.5, 0.12, 0.02, 0.6))
	title.add_theme_constant_override("shadow_offset_y", 4)
	var sub := _label("England, in the year of the Great Mortality, 1349", 24, Color(0.8, 0.76, 0.7))
	sub.position = Vector2(0, 320)
	sub.add_theme_font_override("font", Fonts.serif_italic())
	var start := _label("Press Enter to begin", 26, Color(0.95, 0.92, 0.85))
	start.position = Vector2(0, 450)
	var pulse := create_tween().set_loops()
	pulse.tween_property(start, "modulate:a", 0.35, 1.0)
	pulse.tween_property(start, "modulate:a", 1.0, 1.0)

	var extra := "O: sound     T: combat test"
	if Constants.DEBUG_MODE:
		extra += "\nChapter 1: F2 prologue · F3 road · F4 road fight · F5 Ashby · F6 chapel · F7 night fight · F8 ending" \
			+ "\nChapter 2: F9 river road · F10 Staithe · F11 tollhouse · F12 bridge · F1 ending"
	var help := _label(extra, 15, Color(1, 1, 1, 0.4))
	help.position = Vector2(0, 630)

func _label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.size = Vector2(1280, 80)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	add_child(l)
	return l

func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_transitioning:
		return
	if event.is_action_pressed("interact"):
		GameState.start_new_game()
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_T:
		GameState.run_action({"type": "battle", "id": "test"})
