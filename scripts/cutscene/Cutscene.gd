extends Control

## Cinematic text-card cutscene, built from data/cutscenes/<id>.json:
##   "sky":     [top color, bottom color] of the background gradient
##   "glow":    color of the light on the horizon
##   "embers":  true for drifting embers
##   "falling": true for red lights streaking down the sky
##   "cards":   [{"heading"?: "...", "text": "...", "title"?: true, "if"?: "flag"}, ...]
##   "music":   track to play (see assets/music/README.md)
##   "next":    action to run when it ends
## Space / Enter / click advances a card; cards also advance on their own after a while.
## Esc skips the whole cutscene at once, whatever is on screen.

signal _advanced

const BAR_HEIGHT := 78.0
const TEXT_WIDTH := 860.0

var data: Dictionary
var view: Vector2

var _bars: Array[ColorRect] = []
var _heading: Label
var _body: Label
var _rule: ColorRect
var _hint: Label
var _waiting: bool = false
var _glow: TextureRect
var _streak_timer: float = 2.0

func _ready() -> void:
	view = get_viewport_rect().size
	# Size the root explicitly: anchors alone don't size a root Control
	position = Vector2.ZERO
	size = view
	data = GameState.load_json("res://data/cutscenes/%s.json" % GameState.current_cutscene_id)

	Sound.play_music_for(data)
	_build_sky()
	if data.get("embers", false):
		add_child(Embers.create(view))
	_build_vignette()
	_build_text()
	_build_bars()
	_play()

# --- Building --------------------------------------------------------------

func _gradient_texture(colors: Array, offsets: Array, fill_from: Vector2, fill_to: Vector2, radial: bool = false) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 256
	tex.height = 256
	tex.fill = GradientTexture2D.FILL_RADIAL if radial else GradientTexture2D.FILL_LINEAR
	tex.fill_from = fill_from
	tex.fill_to = fill_to
	return tex

func _full_rect(tex: Texture2D) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.size = view
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r

func _build_sky() -> void:
	var sky: Array = data.get("sky", ["#06050a", "#2a0e0a"])
	_full_rect(_gradient_texture([Color(sky[0]), Color(sky[0]).lerp(Color(sky[1]), 0.35), Color(sky[1])],
		[0.0, 0.55, 1.0], Vector2(0.5, 0.0), Vector2(0.5, 1.0)))

	# Glow on the horizon, behind the hills
	var glow_color := Color(data.get("glow", "#c2451c"))
	var clear := Color(glow_color, 0.0)
	_glow = _full_rect(_gradient_texture([Color(glow_color, 0.55), clear], [0.0, 1.0],
		Vector2(0.5, 1.0), Vector2(0.5, 0.35), true))
	var pulse := create_tween().set_loops()
	pulse.tween_property(_glow, "modulate:a", 0.65, 3.5).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(_glow, "modulate:a", 1.0, 3.5).set_trans(Tween.TRANS_SINE)

	# Two ranges of hills in silhouette
	_add_hills(view.y - 190.0, 70.0, Color("#120a0c"), 11)
	_add_hills(view.y - 130.0, 50.0, Color("#060405"), 29)

func _add_hills(base_y: float, height: float, color: Color, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var points := PackedVector2Array()
	points.append(Vector2(0, view.y))
	var x := 0.0
	var phase := rng.randf() * TAU
	while x <= view.x + 40.0:
		var y := base_y - height * (0.5 + 0.35 * sin(x / 260.0 + phase) + 0.15 * sin(x / 90.0 + phase * 2.0))
		y += rng.randf_range(-3.0, 3.0)
		points.append(Vector2(x, y))
		x += 24.0
	points.append(Vector2(view.x + 40.0, view.y))
	var poly := Polygon2D.new()
	poly.polygon = points
	poly.color = color
	add_child(poly)

func _build_vignette() -> void:
	_full_rect(_gradient_texture([Color(0, 0, 0, 0), Color(0, 0, 0, 0.75)], [0.45, 1.0],
		Vector2(0.5, 0.5), Vector2(1.05, 1.05), true))

func _build_text() -> void:
	var left := (view.x - TEXT_WIDTH) / 2.0

	_heading = Label.new()
	_heading.position = Vector2(left, 0)
	_heading.size = Vector2(TEXT_WIDTH, 80)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.add_theme_font_override("font", Fonts.serif())
	_heading.add_theme_color_override("font_color", Color(0.98, 0.7, 0.38))
	_heading.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_heading.add_theme_constant_override("shadow_offset_y", 3)
	add_child(_heading)

	_rule = ColorRect.new()
	_rule.size = Vector2(120, 1)
	_rule.position = Vector2((view.x - 120) / 2.0, 0)
	_rule.color = Color(0.98, 0.7, 0.38, 0.6)
	add_child(_rule)

	_body = Label.new()
	_body.position = Vector2(left, 0)
	_body.size = Vector2(TEXT_WIDTH, 10)
	_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_font_override("font", Fonts.serif())
	_body.add_theme_font_size_override("font_size", 30)
	_body.add_theme_constant_override("line_spacing", 8)
	_body.add_theme_color_override("font_color", Color(0.93, 0.89, 0.82))
	_body.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_body.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_body)

	_hint = Label.new()
	_hint.text = "Space  continue      Esc  skip"
	_hint.size = Vector2(view.x - 64, 24)
	_hint.position = Vector2(32, view.y - BAR_HEIGHT / 2.0 - 12)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	_hint.modulate.a = 0.0

	_set_text_alpha(0.0)

func _build_bars() -> void:
	for i in range(2):
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.size = Vector2(view.x, BAR_HEIGHT)
		bar.position = Vector2(0, -BAR_HEIGHT if i == 0 else view.y)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bar)
		_bars.append(bar)
	add_child(_hint)

# --- Playing ---------------------------------------------------------------

func _play() -> void:
	var bars_in := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	bars_in.tween_property(_bars[0], "position:y", 0.0, 1.2)
	bars_in.tween_property(_bars[1], "position:y", view.y - BAR_HEIGHT, 1.2)
	bars_in.tween_property(_hint, "modulate:a", 1.0, 2.0).set_delay(1.5)
	await get_tree().create_timer(1.2).timeout

	for card in data.get("cards", []):
		if not GameState.check(card.get("if", "")):
			continue
		_layout_card(card)
		var rise := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		for node in [_heading, _body, _rule]:
			var target_y: float = node.position.y
			node.position.y = target_y + 14.0
			rise.tween_property(node, "position:y", target_y, 1.4)
		rise.tween_method(_set_text_alpha, 0.0, 1.0, 1.2)
		if not card.get("title", false):
			Sound.play_voice("Narrator", spoken_text(card))
		await rise.finished

		# Advance on a key press, or by itself once there's been time to read it
		var reading_time: float = 3.0 + (card.get("text", "") as String).length() * 0.05
		reading_time = maxf(reading_time, Sound.voice_seconds_left() + 0.8)
		_waiting = true
		var auto := get_tree().create_timer(reading_time)
		auto.timeout.connect(func(): if _waiting: _advanced.emit())
		await _advanced
		_waiting = false
		Sound.stop_voice()

		var fade := create_tween()
		fade.tween_method(_set_text_alpha, 1.0, 0.0, 0.7)
		await fade.finished
		await get_tree().create_timer(0.25).timeout

	var bars_out := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	bars_out.tween_property(_hint, "modulate:a", 0.0, 0.4)
	_leave()

func _leave() -> void:
	# Does nothing if we're already on the way out
	GameState.run_action(data.get("next", {"type": "title"}))

## What the narrator reads: the heading, a pause, then the text (tools/voice/list_lines.py must match)
static func spoken_text(card: Dictionary) -> String:
	return "%s. ... %s" % [card.heading, card.text] if card.has("heading") else card.text

func _layout_card(card: Dictionary) -> void:
	var is_title: bool = card.get("title", false)
	var heading: String = card.get("heading", "")
	var text: String = card.get("text", "")

	_heading.text = text if is_title else heading
	_heading.add_theme_font_size_override("font_size", 84 if is_title else 52)
	_heading.visible = _heading.text != ""
	_body.text = "" if is_title else text
	_body.add_theme_font_override("font", Fonts.serif_italic() if heading != "" else Fonts.serif())
	_rule.visible = heading != "" or is_title

	# Measure, then center the whole block vertically between the bars
	var heading_h := 0.0
	if _heading.visible:
		heading_h = _heading.get_theme_font("font").get_height(_heading.get_theme_font_size("font_size")) + 10.0
		_heading.size.y = heading_h
	var body_h := 0.0
	if _body.text != "":
		_body.size = Vector2(TEXT_WIDTH, 10)
		body_h = _body.get_minimum_size().y
		_body.size.y = body_h
	var gap := 28.0 if _rule.visible and _body.text != "" else 0.0
	var total := heading_h + gap + body_h
	var top := (view.y - total) / 2.0 - 10.0
	_heading.position.y = top
	_rule.position.y = top + heading_h + gap / 2.0
	_body.position.y = top + heading_h + gap

func _set_text_alpha(a: float) -> void:
	_heading.modulate.a = a
	_body.modulate.a = a
	_rule.modulate.a = a * 0.6

# --- Falling lights ----------------------------------------------------------

func _process(delta: float) -> void:
	if not data.get("falling", false):
		return
	_streak_timer -= delta
	if _streak_timer <= 0.0:
		_streak_timer = randf_range(2.5, 5.5)
		_spawn_streak()

func _spawn_streak() -> void:
	var line := Line2D.new()
	line.width = 2.0
	line.default_color = Color(1.0, 0.55, 0.3)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.35, 0.15, 0.0))
	ramp.set_color(1, Color(1.0, 0.85, 0.6, 1.0))
	line.gradient = ramp
	line.points = PackedVector2Array([Vector2(-60, -90), Vector2.ZERO])
	var start := Vector2(randf_range(view.x * 0.15, view.x * 0.85), BAR_HEIGHT + randf_range(0, 60))
	line.position = start
	# Keep streaks behind the hills: insert just after the sky and glow layers
	add_child(line)
	move_child(line, 2)
	var end := start + Vector2(randf_range(60, 140), randf_range(160, 260))
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(line, "position", end, 1.6).set_ease(Tween.EASE_IN)
	tween.tween_property(line, "modulate:a", 0.0, 1.6).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(line.queue_free)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel"):
		_leave()
		return
	if not _waiting:
		return
	if event.is_action_pressed("interact") or (event is InputEventMouseButton and event.pressed):
		_advanced.emit()
