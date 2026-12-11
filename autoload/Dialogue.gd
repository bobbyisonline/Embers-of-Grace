extends CanvasLayer

## Dialogue box. Autoloaded as "Dialogue".
## Usage:  await Dialogue.play("ashby_maud")
##
## Lines live in data/dialogue/*.json as  { "id": [ line, line, ... ] }. A line is one of:
##   {"speaker": "Aldric", "text": "..."}   speech: portrait + name (see data/characters.json)
##   {"text": "..."}                       caption: what's physically there, no portrait
##   {"hint": "..."}                       tutorial tip, styled apart from the story
##   {"item": "Poultice", "give": "poultice"}  item received: small gold banner
##   {"fx": "flash", "color": "#ffe7a8"}   screen flash;  {"fx": "shake"}  camera shake
##   {"music": "nightfall"}               change the music ("" fades it out)
##   {"speaker": "Aldric", "choice": [{"text": "...", "set"?: "flag", "then"?: "dialogue_id"}, ...]}
##                                         the player picks one; "then" plays, and these lines carry on
## Any line may have "if": a condition (see GameState.check); it's skipped when that doesn't hold.
## Speech plays a voice recording if there is one (see Sound.play_voice). Captions are never voiced.
## A spoken line may have "voice": how the generated recording should say it (see tools/voice/generate.py).
## Any line may also carry "set": "flag" or "give": "item".

signal _advanced
signal _chosen(index: int)

const DIALOGUE_DIR := "res://data/dialogue/"
const CHARS_PER_SECOND := 50.0
const PORTRAIT_SIZE := 148.0

var is_active: bool = false

var _lines_by_id: Dictionary = {}
var _characters: Dictionary = {}
var _blocker: Control
var _flash: ColorRect
var _panel: Panel
var _style_speech: StyleBoxFlat
var _style_caption: StyleBoxFlat
var _style_hint: StyleBoxFlat
var _style_item: StyleBoxFlat
var _portrait_frame: Panel
var _portrait: TextureRect
var _name_label: Label
var _tip_label: Label
var _text_label: Label
var _arrow: Label
var _typing: bool = false
var _chars: float = 0.0
var _accept_after_msec: int = 0
var _options_box: VBoxContainer
var _options: Array[Label] = []   # empty unless a choice is being made
var _option: int = 0

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_blocker.visible = false

func _make_style(bg: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(6)
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.shadow_size = 8
	return s

func _build_ui() -> void:
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	add_child(_flash)

	# Full-screen blocker so clicks during dialogue never reach the battle grid
	_blocker = Control.new()
	_blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_blocker)

	_style_speech = _make_style(Color(0.07, 0.055, 0.05, 0.95), Color(0.72, 0.55, 0.28))
	_style_caption = _make_style(Color(0.03, 0.03, 0.04, 0.82), Color(1, 1, 1, 0.12))
	_style_hint = _make_style(Color(0.06, 0.09, 0.14, 0.95), Color(0.45, 0.62, 0.85, 0.8))
	_style_item = _make_style(Color(0.09, 0.07, 0.04, 0.95), Color(0.85, 0.66, 0.36, 0.9))

	_panel = Panel.new()
	_panel.anchor_left = 0.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_blocker.add_child(_panel)

	_portrait_frame = Panel.new()
	_portrait_frame.position = Vector2(16, 16)
	_portrait_frame.size = Vector2(PORTRAIT_SIZE + 6, PORTRAIT_SIZE + 6)
	_panel.add_child(_portrait_frame)
	_portrait = TextureRect.new()
	_portrait.position = Vector2(3, 3)
	_portrait.size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_portrait_frame.add_child(_portrait)

	_name_label = Label.new()
	_name_label.add_theme_font_override("font", Fonts.serif())
	_name_label.add_theme_font_size_override("font_size", 26)
	_panel.add_child(_name_label)

	_tip_label = Label.new()
	_tip_label.text = "TIP"
	_tip_label.add_theme_font_size_override("font_size", 14)
	_tip_label.add_theme_color_override("font_color", Color(0.55, 0.72, 0.95))
	_panel.add_child(_tip_label)

	_text_label = Label.new()
	_text_label.anchor_right = 1.0
	_text_label.anchor_bottom = 1.0
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_text_label)

	_options_box = VBoxContainer.new()
	_options_box.add_theme_constant_override("separation", 10)
	_options_box.visible = false
	_panel.add_child(_options_box)

	_arrow = Label.new()
	_arrow.text = "▼"
	_arrow.anchor_left = 1.0
	_arrow.anchor_top = 1.0
	_arrow.anchor_right = 1.0
	_arrow.anchor_bottom = 1.0
	_arrow.offset_left = -34
	_arrow.offset_top = -30
	_arrow.add_theme_color_override("font_color", Color(0.95, 0.72, 0.35))
	_panel.add_child(_arrow)

## Lay the box out for one of the three line styles
func _apply_style(style: String, speaker: String) -> void:
	_portrait_frame.visible = style == "speech"
	_name_label.visible = style == "speech"
	_tip_label.visible = style == "hint"
	var centered := style == "caption" or style == "item"
	_text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	_text_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER if centered else VERTICAL_ALIGNMENT_TOP

	match style:
		"speech":
			_panel.add_theme_stylebox_override("panel", _style_speech)
			_set_panel_rect(60, 192, 28)
			var info: Dictionary = _characters.get(speaker, {})
			var accent := Color(info.get("color", "#f2b65a"))
			_name_label.text = speaker
			_name_label.add_theme_color_override("font_color", accent)
			_name_label.position = Vector2(PORTRAIT_SIZE + 44, 14)
			var tex := PortraitArt.get_portrait(info.get("portrait", ""))
			_portrait.texture = tex
			# Pixel placeholders stay crisp; illustrated portraits are smoothed
			_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if tex is ImageTexture else CanvasItem.TEXTURE_FILTER_LINEAR
			var frame := StyleBoxFlat.new()
			frame.bg_color = Color.BLACK
			frame.border_color = accent.darkened(0.2)
			frame.set_border_width_all(3)
			frame.set_corner_radius_all(4)
			_portrait_frame.add_theme_stylebox_override("panel", frame)
			_set_text_rect(PORTRAIT_SIZE + 44, 54, 30, 18)
			_text_label.add_theme_font_override("font", Fonts.serif())
			_text_label.add_theme_font_size_override("font_size", 25)
			_text_label.add_theme_color_override("font_color", Color(0.95, 0.92, 0.86))
		"caption":
			_panel.add_theme_stylebox_override("panel", _style_caption)
			_set_panel_rect(220, 128, 40)
			_set_text_rect(30, 16, 30, 16)
			_text_label.add_theme_font_override("font", Fonts.serif_italic())
			_text_label.add_theme_font_size_override("font_size", 24)
			_text_label.add_theme_color_override("font_color", Color(0.82, 0.8, 0.76))
		"item":
			_panel.add_theme_stylebox_override("panel", _style_item)
			_set_panel_rect(400, 76, 40)
			_set_text_rect(20, 8, 20, 8)
			_text_label.add_theme_font_override("font", Fonts.serif())
			_text_label.add_theme_font_size_override("font_size", 26)
			_text_label.add_theme_color_override("font_color", Color(0.97, 0.82, 0.5))
		"hint":
			_panel.add_theme_stylebox_override("panel", _style_hint)
			_set_panel_rect(220, 118, 40)
			_tip_label.position = Vector2(24, 12)
			_set_text_rect(24, 34, 30, 12)
			_text_label.remove_theme_font_override("font")
			_text_label.add_theme_font_size_override("font_size", 19)
			_text_label.add_theme_color_override("font_color", Color(0.86, 0.9, 0.96))

## Panel inset from the left/right edges, with a height and a gap from the bottom
func _set_panel_rect(side: float, height: float, bottom_gap: float) -> void:
	_panel.offset_left = side
	_panel.offset_right = -side
	_panel.offset_top = -height - bottom_gap
	_panel.offset_bottom = -bottom_gap

func _set_text_rect(left: float, top: float, right: float, bottom: float) -> void:
	_text_label.offset_left = left
	_text_label.offset_top = top
	_text_label.offset_right = -right
	_text_label.offset_bottom = -bottom

## Play a dialogue by id. Awaitable.
func play(id: String) -> void:
	var lines := get_lines(id)
	if lines.is_empty():
		push_warning("[Dialogue] No dialogue with id '%s'" % id)
		return
	await play_lines(lines)

func get_lines(id: String) -> Array:
	if _lines_by_id.is_empty() or Constants.DEBUG_MODE:
		_load_all()
	return _lines_by_id.get(id, [])

func _load_all() -> void:
	_lines_by_id.clear()
	_characters = GameState.load_json("res://data/characters.json")
	var dir := DirAccess.open(DIALOGUE_DIR)
	if dir == null:
		push_error("[Dialogue] Missing folder %s" % DIALOGUE_DIR)
		return
	for file_name in dir.get_files():
		if file_name.ends_with(".json"):
			var data = GameState.load_json(DIALOGUE_DIR + file_name)
			if data is Dictionary:
				_lines_by_id.merge(data, true)

func play_lines(lines: Array) -> void:
	if _characters.is_empty():
		_load_all()
	# Never run two conversations in the same box: wait for the current one
	while is_active:
		await EventBus.dialogue_ended
	is_active = true
	_blocker.visible = true
	_panel.visible = false
	EventBus.dialogue_started.emit("")

	await _play_sequence(lines)

	_blocker.visible = false
	await get_tree().process_frame
	is_active = false
	EventBus.dialogue_ended.emit()

func _play_sequence(lines: Array) -> void:
	for line in lines:
		if not GameState.check(line.get("if", "")):
			continue
		if line.has("choice"):
			var picked: Dictionary = await _ask(line)
			if picked.has("set"):
				GameState.set_flag(picked.set)
			if picked.has("then"):
				await _play_sequence(get_lines(picked.then))
			continue
		if line.has("set"):
			GameState.set_flag(line.set)
		if line.has("give"):
			GameState.give_item(line.give)
		Sound.play_music_for(line)
		if line.has("fx"):
			_panel.visible = false
			await _play_fx(line)
		if not (line.has("text") or line.has("hint") or line.has("item")):
			continue

		var style := "caption"
		if line.has("item"):
			style = "item"
		elif line.has("hint"):
			style = "hint"
		elif line.has("speaker"):
			style = "speech"
		_apply_style(style, line.get("speaker", ""))
		match style:
			"item": _text_label.text = "Received  ·  %s" % line.item
			"hint": _text_label.text = line.hint
			_: _text_label.text = line.text
		_text_label.visible_characters = 0
		_chars = 0.0
		_typing = true
		_arrow.visible = false
		_panel.visible = true
		_accept_after_msec = Time.get_ticks_msec() + 150
		if style == "speech":
			Sound.play_voice(line.speaker, line.text)
		await _advanced
		Sound.stop_voice()

## Show the options under the speaker's name and wait for one to be picked
func _ask(line: Dictionary) -> Dictionary:
	_apply_style("speech", line.get("speaker", "Aldric"))
	_typing = false
	_text_label.visible = false
	_arrow.visible = false
	_options_box.position = Vector2(PORTRAIT_SIZE + 44, 60)
	for i in line.choice.size():
		var label := Label.new()
		label.text = line.choice[i].text
		label.add_theme_font_override("font", Fonts.serif())
		label.add_theme_font_size_override("font_size", 25)
		label.mouse_filter = Control.MOUSE_FILTER_STOP
		label.mouse_entered.connect(_highlight_option.bind(i))
		_options_box.add_child(label)
		_options.append(label)
	_highlight_option(0)
	_options_box.visible = true
	_panel.visible = true
	_accept_after_msec = Time.get_ticks_msec() + 350   # don't pick one by mashing through the talk before it

	var index: int = await _chosen

	for label in _options:
		label.queue_free()
	_options.clear()
	_options_box.visible = false
	_text_label.visible = true
	return line.choice[index]

func _highlight_option(index: int) -> void:
	_option = index
	for i in _options.size():
		var on := i == index
		_options[i].add_theme_color_override("font_color", Color(1.0, 0.8, 0.42) if on else Color(0.72, 0.68, 0.62))
		_options[i].text = ("\u25b8  " if on else "    ") + _options[i].text.substr(_options[i].text.find("\u25b8") + 1).strip_edges()

func _choice_input(event: InputEvent) -> void:
	if event.is_action_pressed("move_up") or event.is_action_pressed("move_down"):
		var step := -1 if event.is_action_pressed("move_up") else 1
		_highlight_option(posmod(_option + step, _options.size()))
		get_viewport().set_input_as_handled()
		return
	var clicked: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
		and _options[_option].get_global_rect().has_point(event.position)
	if not (clicked or event.is_action_pressed("interact")):
		return
	get_viewport().set_input_as_handled()
	if Time.get_ticks_msec() >= _accept_after_msec:
		_chosen.emit(_option)

func _play_fx(line: Dictionary) -> void:
	match line.fx:
		"flash":
			var c := Color(line.get("color", "#ffffff"))
			_flash.color = Color(c, 0.0)
			var t := create_tween()
			t.tween_property(_flash, "color:a", 0.85, 0.25).set_ease(Tween.EASE_OUT)
			t.tween_property(_flash, "color:a", 0.0, 1.1).set_ease(Tween.EASE_IN)
			await t.finished
		"shake":
			var cam := get_viewport().get_camera_2d()
			if cam:
				var t := create_tween()
				for i in range(10):
					t.tween_property(cam, "offset", Vector2(randf_range(-3, 3), randf_range(-2, 2)), 0.05)
				t.tween_property(cam, "offset", Vector2.ZERO, 0.05)
				await t.finished
			await get_tree().create_timer(0.3).timeout

func _process(delta: float) -> void:
	if not _typing:
		if is_active and _options.is_empty():
			_arrow.modulate.a = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 150.0)
		return
	_chars += delta * CHARS_PER_SECOND * GameState.text_speed
	_text_label.visible_characters = int(_chars)
	if _text_label.visible_characters >= _text_label.get_total_character_count():
		_finish_typing()

func _finish_typing() -> void:
	_typing = false
	_text_label.visible_characters = -1
	_arrow.visible = true

func _input(event: InputEvent) -> void:
	if not is_active or not _blocker.visible or not _panel.visible or get_tree().paused:
		return
	if not _options.is_empty():
		_choice_input(event)
		return
	var pressed: bool = event.is_action_pressed("interact") \
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	if Time.get_ticks_msec() < _accept_after_msec:
		return
	if _typing:
		_finish_typing()
	else:
		_advanced.emit()
