extends Control

## Title screen: the painted moor from TitleArt, with drifting fog, twinkling stars,
## an ember flickering in Hallowmere's window and lights falling out of the sky.
## Menu: Continue (newest save), New Game, Load Game, Settings, Quit.

const SavePage := preload("res://scripts/ui/SavePage.gd")
const PX := 4   # painting pixel size on screen

var _menu: VBoxContainer
var _buttons: Array[Button] = []
var _overlay: Control        # load or settings panel, when open
var _overlay_settings: bool = false
var _return_focus: Control
var _fx: Control
var _falling: Array = []     # [{pos, vel, trail: Array}]
var _next_fall: float = 1.5
var _twinkle: Array = []     # [{pos, phase, speed}]
var _fog: Array[TextureRect] = []
var _time: float = 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameState.in_game = false
	Sound.play_music("embers")
	var view := get_viewport_rect().size

	var paint := TextureRect.new()
	paint.texture = ImageTexture.create_from_image(TitleArt.build())
	paint.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	paint.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	paint.stretch_mode = TextureRect.STRETCH_SCALE
	paint.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(paint)

	_build_fog()
	_fx = Control.new()
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 14:
		_twinkle.append({"pos": Vector2(rng.randi_range(70, 318), rng.randi_range(2, 70)),
			"phase": rng.randf() * TAU, "speed": rng.randf_range(0.6, 1.8)})
	add_child(Embers.create(view))
	add_child(_vignette())

	_build_title()
	_build_menu()
	_build_footer()

	# The words come up out of the dark
	for node in [get_node("Title"), get_node("Sub"), _menu]:
		node.modulate.a = 0.0
	var t := create_tween()
	t.tween_interval(0.4)
	t.tween_property(get_node("Title"), "modulate:a", 1.0, 1.6)
	t.parallel().tween_property(get_node("Sub"), "modulate:a", 1.0, 1.6).set_delay(0.6)
	t.tween_property(_menu, "modulate:a", 1.0, 0.8)
	_buttons[0].grab_focus()

# --- Building --------------------------------------------------------------

func _build_fog() -> void:
	for i in 2:
		var noise := FastNoiseLite.new()
		noise.seed = 40 + i
		noise.frequency = 0.012
		noise.fractal_octaves = 4
		var tex := NoiseTexture2D.new()
		tex.width = 512
		tex.height = 128
		tex.seamless = true
		tex.noise = noise
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0.75, 0.5, 0.5, 1)])
		g.offsets = PackedFloat32Array([0.45, 1.0])
		tex.color_ramp = g
		var r := TextureRect.new()
		r.texture = tex
		r.stretch_mode = TextureRect.STRETCH_TILE
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.position = Vector2(-512, 440 + i * 70)
		r.size = Vector2(1280 + 1024, 160)
		r.modulate = Color(1, 1, 1, 0.16 - i * 0.04)
		add_child(r)
		_fog.append(r)

func _vignette() -> TextureRect:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.6)])
	g.offsets = PackedFloat32Array([0.55, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.45)
	tex.fill_to = Vector2(1.15, 1.1)
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _build_title() -> void:
	var title := MenuStyle.label("Embers of Grace", 92, Color(0.99, 0.7, 0.34), true)
	title.name = "Title"
	title.add_theme_color_override("font_shadow_color", Color(0.6, 0.12, 0.02, 0.7))
	title.add_theme_constant_override("shadow_offset_y", 0)
	title.add_theme_constant_override("shadow_outline_size", 18)
	title.add_theme_color_override("font_outline_color", Color(0.12, 0.03, 0.02))
	title.add_theme_constant_override("outline_size", 6)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 92)
	title.size = Vector2(1280, 120)
	add_child(title)

	var sub := VBoxContainer.new()
	sub.name = "Sub"
	sub.position = Vector2(440, 214)
	sub.size = Vector2(400, 60)
	sub.add_theme_constant_override("separation", 6)
	add_child(sub)
	sub.add_child(MenuStyle.rule(400))
	var line := MenuStyle.label("England, in the year of the Great Mortality", 22, Color(0.88, 0.82, 0.74))
	line.add_theme_font_override("font", Fonts.serif_italic())
	line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	line.add_theme_constant_override("outline_size", 4)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_child(line)
	var year := MenuStyle.label("MCCCXLIX", 18, Color(0.95, 0.78, 0.45, 0.8), true)
	year.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_child(year)

func _build_menu() -> void:
	# A soft pool of shadow behind the choices, so they read against the sky
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.02, 0.01, 0.02, 0.6), Color(0.02, 0.01, 0.02, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var shade := TextureRect.new()
	shade.texture = tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.position = Vector2(390, 350)
	shade.size = Vector2(500, 320)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_menu = VBoxContainer.new()
	_menu.position = Vector2(490, 380)
	_menu.size = Vector2(300, 260)
	_menu.add_theme_constant_override("separation", 2)
	add_child(_menu)
	var latest := GameState.latest_slot()
	if latest != -1:
		_add_button("Continue", func(): GameState.load_game(latest))
	_add_button("New Game", func(): GameState.start_new_game())
	var load_b := _add_button("Load Game", func(): _open_overlay(false))
	load_b.disabled = latest == -1
	_add_button("Settings", func(): _open_overlay(true))
	_add_button("Quit", func(): get_tree().quit())

func _add_button(text: String, action: Callable) -> Button:
	var b := MenuStyle.button(text, 30)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	var plain := StyleBoxEmpty.new()
	plain.content_margin_top = 4
	plain.content_margin_bottom = 4
	for state in ["normal", "hover", "focus", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(state, plain)
	b.add_theme_color_override("font_color", Color(0.9, 0.86, 0.8, 0.8))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	b.add_theme_constant_override("outline_size", 5)
	b.focus_entered.connect(func(): b.text = "✦   %s   ✦" % text)
	b.focus_exited.connect(func(): b.text = text)
	b.pressed.connect(func():
		if not GameState.is_transitioning and _overlay == null:
			action.call())
	_menu.add_child(b)
	_buttons.append(b)
	return b

func _build_footer() -> void:
	var extra := "Arrows / mouse: choose     Enter: select     T: combat test"
	if Constants.DEBUG_MODE:
		extra += "\nChapter 1: F2 prologue · F3 road · F4 road fight · F5 Ashby · F6 chapel · F7 night fight · F8 ending" \
			+ "\nChapter 2: F9 river road · F10 Staithe · F11 tollhouse · F12 bridge · F1 ending"
	var help := MenuStyle.label(extra, 14, Color(1, 1, 1, 0.38))
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_color_override("font_outline_color", Color.BLACK)
	help.add_theme_constant_override("outline_size", 3)
	help.position = Vector2(0, 650)
	help.size = Vector2(1280, 60)
	add_child(help)

# --- Load and settings panels ----------------------------------------------

func _open_overlay(settings: bool) -> void:
	_overlay_settings = settings
	_return_focus = get_viewport().gui_get_focus_owner()
	_overlay = ColorRect.new()
	_overlay.color = Color(0, 0, 0, 0.6)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var panel := MenuStyle.panel(30)
	panel.custom_minimum_size = Vector2(640 if settings else 760, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	if settings:
		box.add_child(MenuStyle.heading("Settings"))
		box.add_child(MenuStyle.rule())
		var s := SettingsPanel.new()
		box.add_child(s)
		s.first_control.grab_focus.call_deferred()
	else:
		var page := SavePage.new()
		page.saving = false
		box.add_child(page)
		page.focus_first.call_deferred()
	var hint := MenuStyle.label("Esc: back", 14, MenuStyle.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)

func _close_overlay() -> void:
	if _overlay_settings:
		SettingsPanel.commit()
	_overlay.queue_free()
	_overlay = null
	if _return_focus:
		_return_focus.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_transitioning:
		return
	if _overlay != null:
		if event.is_action_pressed("cancel"):
			get_viewport().set_input_as_handled()
			_close_overlay()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T:
		GameState.in_game = true
		GameState.run_action({"type": "battle", "id": "test"})

# --- Animation -------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	for i in _fog.size():
		var r := _fog[i]
		r.position.x = -512.0 + fmod(_time * (9.0 + i * 6.0), 512.0)
	_next_fall -= delta
	if _next_fall <= 0.0:
		_next_fall = randf_range(2.5, 6.0)
		_falling.append({"pos": Vector2(randf_range(150, 330), randf_range(-4, 30)),
			"vel": Vector2(randf_range(-26, -12), randf_range(30, 46)), "trail": []})
	for f in _falling:
		f.trail.push_front(f.pos)
		if f.trail.size() > 14:
			f.trail.pop_back()
		f.pos += f.vel * delta
	_falling = _falling.filter(func(f): return f.pos.y < 120)
	_fx.queue_redraw()

func _snap(p: Vector2) -> Vector2:
	return (p.floor()) * PX

func _draw_fx() -> void:
	# Stars that twinkle
	for s in _twinkle:
		var a: float = 0.5 + 0.5 * sin(_time * s.speed + s.phase)
		_fx.draw_rect(Rect2(_snap(s.pos), Vector2(PX, PX)), Color(0.92, 0.9, 1.0, a * 0.8))
	# The ember in Hallowmere's window: a slow, uneven flicker
	var w := Vector2(TitleArt.window()) + Vector2(1, 0)
	var flick := 0.65 + 0.2 * sin(_time * 2.3) + 0.15 * sin(_time * 7.1 + 1.0)
	for ring in [[7.0, 0.05], [4.5, 0.09], [2.5, 0.16]]:
		for y in range(-int(ring[0]), int(ring[0]) + 1):
			for x in range(-int(ring[0]), int(ring[0]) + 1):
				if Vector2(x, y).length() <= ring[0]:
					_fx.draw_rect(Rect2(_snap(w + Vector2(x, y)), Vector2(PX, PX)), Color(1.0, 0.5, 0.2, ring[1] * flick))
	# Lights falling out of the sky
	for f in _falling:
		var trail: Array = f.trail
		for i in trail.size():
			var t := 1.0 - i / float(trail.size())
			_fx.draw_rect(Rect2(_snap(trail[i]), Vector2(PX, PX)), Color(1.0, 0.45 + 0.3 * t, 0.2, 0.55 * t))
		_fx.draw_rect(Rect2(_snap(f.pos) - Vector2(PX, PX), Vector2(PX * 3, PX * 3)), Color(1.0, 0.55, 0.25, 0.25))
		_fx.draw_rect(Rect2(_snap(f.pos), Vector2(PX, PX)), Color(1.0, 0.92, 0.7))
