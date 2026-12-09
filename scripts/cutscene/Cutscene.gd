extends Control

## Text-card cutscene, built from data/cutscenes/<id>.json:
##   "bg":     background color
##   "embers": true for falling embers
##   "cards":  [{"text": "...", "title": true?}, ...]
##   "next":   action to run when it ends

signal _advanced

var data: Dictionary
var _label: Label
var _hint: Label
var _waiting: bool = false

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	data = GameState.load_json("res://data/cutscenes/%s.json" % GameState.current_cutscene_id)

	var bg := ColorRect.new()
	bg.color = Color(data.get("bg", "#0d0a0c"))
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	if data.get("embers", false):
		add_child(Embers.create(get_viewport_rect().size))

	_label = Label.new()
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.offset_left = 180
	_label.offset_right = -180
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.8))
	add_child(_label)

	_hint = Label.new()
	_hint.text = "Space ▼"
	_hint.position = Vector2(1150, 670)
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	add_child(_hint)

	_play()

func _play() -> void:
	await get_tree().create_timer(0.6).timeout
	for card in data.get("cards", []):
		var is_title: bool = card.get("title", false)
		_label.text = card.text
		_label.add_theme_font_size_override("font_size", 64 if is_title else 28)
		_label.add_theme_color_override("font_color",
			Color(0.98, 0.66, 0.3) if is_title else Color(0.92, 0.88, 0.8))
		_label.modulate.a = 0.0
		var fade_in := create_tween()
		fade_in.tween_property(_label, "modulate:a", 1.0, 0.9)
		await fade_in.finished
		_waiting = true
		await _advanced
		_waiting = false
		var fade_out := create_tween()
		fade_out.tween_property(_label, "modulate:a", 0.0, 0.5)
		await fade_out.finished
	GameState.run_action(data.get("next", {"type": "title"}))

func _unhandled_input(event: InputEvent) -> void:
	if not _waiting:
		return
	if event.is_action_pressed("interact") or (event is InputEventMouseButton and event.pressed):
		_advanced.emit()
