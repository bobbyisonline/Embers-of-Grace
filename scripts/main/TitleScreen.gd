extends Control

## Title screen: the painted moor from TitleArt under rain, with mist drifting, crows
## turning over the ridge, an ember flickering in Hallowmere's window and, now and then,
## a light falling out of the cloud. The name is cut in pixel letters, ash-grey with heat
## under it. The menu is a short list of pixel words in the dark of the hills: the chosen
## one warms, and a single ember hangs beside it.

const SavePage := preload("res://scripts/ui/SavePage.gd")
const PX := 4                  # painting pixel size on screen
const TITLE_SCALE := 2         # the name is drawn in double-size pixels
const MENU_X := 232            # where the menu's words start, in painting pixels
const MENU_GAP := 11

const IDLE := Color("#7d8582")
const LIT := Color("#e6dcc4")
const DEAD := Color("#363d3b")

var _items: Array = []         # [{text, action, enabled, rect (painting px), idle, lit}]
var _selected: int = 0
var _menu: Control
var _title: TextureRect
var _sub: TextureRect
var _overlay: Control          # load or settings panel, when open
var _overlay_settings: bool = false
var _fx: Control
var _falling: Array = []       # [{pos, vel, trail: Array}]
var _next_fall: float = 2.0
var _rain: Array = []          # [Vector2] in painting pixels
var _crows: Array = []         # [{center, radius, speed, phase}]
var _sparks: Array = []        # rising from the ember by the chosen word: [{pos, life}]
var _fog: Array[TextureRect] = []
var _time: float = 0.0
var _ready_for_input: bool = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameState.in_game = false
	Sound.play_music("embers")
	# The people's 3D models, loaded and cut while the title shows (see KitFigure3D.warm)
	WorkerThreadPool.add_task(KitFigure3D.warm, false, "warm kit figures")

	var paint := _pixel_rect(ImageTexture.create_from_image(TitleArt.build()))
	paint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(paint)
	_build_fog()

	_fx = Control.new()
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	for i in 170:
		_rain.append(Vector2(randf_range(0, 360), randf_range(0, 180)))
	_crows = [{"center": Vector2(170, 64), "radius": Vector2(30, 7), "speed": 0.35, "phase": 0.0},
		{"center": Vector2(182, 58), "radius": Vector2(22, 5), "speed": 0.42, "phase": 2.4}]

	_build_title()
	_build_menu()
	add_child(_vignette())
	_build_footer()

	# The name comes up out of the dark, then the menu
	_title.modulate.a = 0.0
	_sub.modulate.a = 0.0
	_menu.modulate.a = 0.0
	var t := create_tween()
	t.tween_interval(0.4)
	t.tween_property(_title, "modulate:a", 1.0, 1.8)
	t.parallel().tween_property(_sub, "modulate:a", 1.0, 1.4).set_delay(0.9)
	t.tween_property(_menu, "modulate:a", 1.0, 0.7)
	t.tween_callback(_on_intro_done)

func _on_intro_done() -> void:
	_ready_for_input = true
	_menu.queue_redraw()

func _pixel_rect(tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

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
		g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0.62, 0.67, 0.66, 1)])
		g.offsets = PackedFloat32Array([0.42, 1.0])
		tex.color_ramp = g
		var r := TextureRect.new()
		r.texture = tex
		r.stretch_mode = TextureRect.STRETCH_TILE
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.position = Vector2(-512, 430 + i * 80)
		r.size = Vector2(1280 + 1024, 170)
		r.modulate = Color(1, 1, 1, 0.2 - i * 0.05)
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
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _build_title() -> void:
	var img := TitleArt.title_image()
	_title = _pixel_rect(ImageTexture.create_from_image(img))
	_title.size = Vector2(img.get_size()) * PX * TITLE_SCALE
	_title.position = Vector2(floor((320 - img.get_width() * TITLE_SCALE) / 2.0), 12) * PX
	add_child(_title)

	var sub_img := TitleArt.caps_image("ENGLAND. THE YEAR OF THE GREAT MORTALITY", Color("#8f9690"))
	_sub = _pixel_rect(ImageTexture.create_from_image(sub_img))
	_sub.size = Vector2(sub_img.get_size()) * PX
	_sub.position = Vector2(floor((320 - sub_img.get_width()) / 2.0), 12 + img.get_height() * TITLE_SCALE + 2) * PX
	add_child(_sub)

func _build_menu() -> void:
	var latest := GameState.latest_slot()
	var entries: Array = []
	if latest != -1:
		entries.append(["CONTINUE", func(): GameState.load_game(latest), true])
	entries.append(["NEW GAME", func(): GameState.start_new_game(), true])
	entries.append(["LOAD", func(): _open_overlay(false), latest != -1])
	entries.append(["SETTINGS", func(): _open_overlay(true), true])
	entries.append(["QUIT", func(): get_tree().quit(), true])

	var top := 168 - entries.size() * MENU_GAP
	for i in entries.size():
		var idle := TitleArt.caps_image(entries[i][0], IDLE if entries[i][2] else DEAD)
		var lit := TitleArt.caps_image(entries[i][0], LIT)
		_items.append({"text": entries[i][0], "action": entries[i][1], "enabled": entries[i][2],
			"rect": Rect2i(MENU_X, top + i * MENU_GAP, idle.get_width(), idle.get_height()),
			"idle": ImageTexture.create_from_image(idle), "lit": ImageTexture.create_from_image(lit)})

	_menu = Control.new()
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu.mouse_filter = Control.MOUSE_FILTER_PASS
	_menu.draw.connect(_draw_menu)
	_menu.gui_input.connect(_on_menu_input)
	add_child(_menu)

func _build_footer() -> void:
	if not Constants.DEBUG_MODE:
		return
	var help := MenuStyle.label("T combat test   ·   Ch.1: F2 prologue · F3 road · F4 road fight · F5 Ashby · F6 chapel · F7 night fight · F8 ending"
		+ "   ·   Ch.2: F9 river road · F10 Staithe · F11 tollhouse · F12 bridge · F1 ending", 12, Color(1, 1, 1, 0.28))
	help.position = Vector2(12, 698)
	add_child(help)

# --- Menu --------------------------------------------------------------------

func _lit(i: int) -> bool:
	return i == _selected and _overlay == null and _ready_for_input

func _draw_menu() -> void:
	for i in _items.size():
		var item: Dictionary = _items[i]
		var r: Rect2i = item.rect
		var tex: Texture2D = item.lit if _lit(i) else item.idle
		_menu.draw_texture_rect(tex, Rect2(Vector2(r.position) * PX, Vector2(r.size) * PX), false)

func _item_at(screen: Vector2) -> int:
	var p := screen / PX
	for i in _items.size():
		var r: Rect2i = _items[i].rect
		if Rect2(r.position - Vector2i(8, 2), r.size + Vector2i(10, 3)).has_point(p):
			return i
	return -1

func _on_menu_input(event: InputEvent) -> void:
	if not _ready_for_input or _overlay != null or GameState.is_transitioning:
		return
	if event is InputEventMouseMotion:
		var i := _item_at(event.position)
		if i != -1 and _items[i].enabled:
			_select(i)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := _item_at(event.position)
		if i != -1 and _items[i].enabled:
			_select(i)
			_activate()

func _select(i: int) -> void:
	if i == _selected:
		return
	_selected = i
	_menu.queue_redraw()

func _move(dir: int) -> void:
	var i := _selected
	for n in _items.size():
		i = posmod(i + dir, _items.size())
		if _items[i].enabled:
			_select(i)
			return

func _activate() -> void:
	var item: Dictionary = _items[_selected]
	if item.enabled:
		item.action.call()

# --- Load and settings panels ----------------------------------------------

func _open_overlay(settings: bool) -> void:
	_overlay_settings = settings
	_overlay = ColorRect.new()
	_overlay.color = Color(0, 0, 0, 0.6)
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.theme = MenuStyle.theme()
	add_child(_overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(center)
	var panel := MenuStyle.panel(36)
	panel.custom_minimum_size = Vector2(640 if settings else 780, 0)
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
	var hint := MenuStyle.label("Esc: back", 15, MenuStyle.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	_menu.queue_redraw()

func _close_overlay() -> void:
	if _overlay_settings:
		SettingsPanel.commit()
	_overlay.queue_free()
	_overlay = null
	get_viewport().gui_release_focus()
	_menu.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_transitioning:
		return
	if _overlay != null:
		if event.is_action_pressed("cancel"):
			get_viewport().set_input_as_handled()
			_close_overlay()
		return
	if not _ready_for_input:
		# Any key skips the fade-in
		if event is InputEventKey and event.pressed:
			_title.modulate.a = 1.0
			_sub.modulate.a = 1.0
			_menu.modulate.a = 1.0
			_on_intro_done()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_up") or event.is_action_pressed("move_up"):
		_move(-1)
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("move_down"):
		_move(1)
	elif event.is_action_pressed("ui_accept") or event.is_action_pressed("interact"):
		_activate()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T:
		GameState.in_game = true
		GameState.run_action({"type": "battle", "id": "test"})
	else:
		return
	get_viewport().set_input_as_handled()

# --- Animation -------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	for i in _fog.size():
		_fog[i].position.x = -512.0 + fmod(_time * (7.0 + i * 5.0), 512.0)
	# Rain, slanting with the wind
	for i in _rain.size():
		var p: Vector2 = _rain[i] + Vector2(-38, 150) * delta
		if p.y > 180 or p.x < -10:
			p = Vector2(randf_range(0, 360), randf_range(-20, 0))
		_rain[i] = p
	_next_fall -= delta
	if _next_fall <= 0.0:
		_next_fall = randf_range(3.0, 7.0)
		_falling.append({"pos": Vector2(randf_range(170, 330), randf_range(-4, 20)),
			"vel": Vector2(randf_range(-24, -10), randf_range(28, 40)), "trail": []})
	for f in _falling:
		f.trail.push_front(f.pos)
		if f.trail.size() > 12:
			f.trail.pop_back()
		f.pos += f.vel * delta
	_falling = _falling.filter(func(f): return f.pos.y < 120)
	if _ready_for_input and _overlay == null and randf() < delta * 2.0:
		_sparks.append({"pos": _ember_pos() + Vector2(randf_range(-0.5, 0.5), 0), "life": 1.0})
	for s in _sparks:
		s.pos += Vector2(randf_range(-3, 3), -7.0) * delta
		s.life -= delta * 0.8
	_sparks = _sparks.filter(func(s): return s.life > 0.0)
	_fx.queue_redraw()

func _snap(p: Vector2) -> Vector2:
	return p.floor() * PX

func _px(p: Vector2, c: Color) -> void:
	_fx.draw_rect(Rect2(_snap(p), Vector2(PX, PX)), c)

## Where the ember hangs, just left of the chosen word
func _ember_pos() -> Vector2:
	var r: Rect2i = _items[_selected].rect
	return Vector2(r.position.x - 6, r.position.y + 2)

func _draw_fx() -> void:
	# The ember in Hallowmere's window: a slow, uneven flicker
	var w := Vector2(TitleArt.window()) + Vector2(1, 0)
	var flick := 0.65 + 0.2 * sin(_time * 2.3) + 0.15 * sin(_time * 7.1 + 1.0)
	for ring in [[6.0, 0.05], [4.0, 0.08], [2.0, 0.15]]:
		for y in range(-int(ring[0]), int(ring[0]) + 1):
			for x in range(-int(ring[0]), int(ring[0]) + 1):
				if Vector2(x, y).length() <= ring[0]:
					_px(w + Vector2(x, y), Color(1.0, 0.5, 0.2, ring[1] * flick))
	# Crows, turning slowly over the ridge
	for c in _crows:
		var a: float = _time * c.speed + c.phase
		var p: Vector2 = c.center + Vector2(cos(a) * c.radius.x, sin(a) * c.radius.y)
		var up := fmod(_time * 3.0 + c.phase, 1.0) < 0.5
		var ink := Color("#07090a")
		_px(p, ink)
		_px(p + Vector2(-1, -1 if up else 0), ink)
		_px(p + Vector2(1, -1 if up else 0), ink)
		_px(p + Vector2(-2, -1 if up else 1), ink)
		_px(p + Vector2(2, -1 if up else 1), ink)
	# Lights falling out of the cloud
	for f in _falling:
		var trail: Array = f.trail
		for i in trail.size():
			var t := 1.0 - i / float(trail.size())
			_px(trail[i], Color(1.0, 0.45 + 0.3 * t, 0.2, 0.5 * t))
		_px(f.pos, Color(1.0, 0.9, 0.65))
	# Rain over everything
	for p in _rain:
		_px(p, Color(0.62, 0.68, 0.7, 0.16))
		_px(p + Vector2(-0.25, -1), Color(0.62, 0.68, 0.7, 0.1))
	# The ember by the chosen word, and its sparks
	if _ready_for_input and _overlay == null and not _items.is_empty():
		var e := _ember_pos()
		var pulse := 0.75 + 0.25 * sin(_time * 4.0)
		for d in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)]:
			_px(e + d, Color(0.9, 0.35, 0.1, 0.35 * pulse))
		_px(e, Color(1.0, 0.72, 0.35, pulse))
		for s in _sparks:
			_px(s.pos, Color(1.0, 0.6, 0.25, s.life * 0.9))
