extends CanvasLayer

## Dialogue box. Autoloaded as "Dialogue".
## Usage:  await Dialogue.play("ashby_maud")
##
## Lines live in data/dialogue/*.json as  { "id": [ line, line, ... ] }
## A line is {"speaker": "Aldric", "text": "..."}; no speaker = narration.
## A line may also carry "set": "flag" or "give": "item".

signal _advanced

const DIALOGUE_DIR := "res://data/dialogue/"
const CHARS_PER_SECOND := 50.0

var is_active: bool = false

var _lines_by_id: Dictionary = {}
var _blocker: Control
var _panel: Panel
var _name_label: Label
var _text_label: Label
var _arrow: Label
var _typing: bool = false
var _chars: float = 0.0
var _accept_after_msec: int = 0

func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_set_visible(false)

func _build_ui() -> void:
	# Full-screen blocker so clicks during dialogue never reach the battle grid
	_blocker = Control.new()
	_blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_blocker)

	_panel = Panel.new()
	_panel.anchor_left = 0.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 60
	_panel.offset_right = -60
	_panel.offset_top = -200
	_panel.offset_bottom = -28
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.055, 0.05, 0.94)
	style.border_color = Color(0.72, 0.55, 0.28)
	style.set_border_width_all(3)
	style.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", style)
	_blocker.add_child(_panel)

	_name_label = Label.new()
	_name_label.position = Vector2(28, 14)
	_name_label.add_theme_font_size_override("font_size", 22)
	_name_label.add_theme_color_override("font_color", Color(0.95, 0.72, 0.35))
	_panel.add_child(_name_label)

	_text_label = Label.new()
	_text_label.anchor_right = 1.0
	_text_label.anchor_bottom = 1.0
	_text_label.offset_left = 28
	_text_label.offset_top = 50
	_text_label.offset_right = -28
	_text_label.offset_bottom = -16
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.add_theme_font_size_override("font_size", 22)
	_panel.add_child(_text_label)

	_arrow = Label.new()
	_arrow.text = "▼"
	_arrow.anchor_left = 1.0
	_arrow.anchor_top = 1.0
	_arrow.anchor_right = 1.0
	_arrow.anchor_bottom = 1.0
	_arrow.offset_left = -40
	_arrow.offset_top = -36
	_arrow.add_theme_color_override("font_color", Color(0.95, 0.72, 0.35))
	_panel.add_child(_arrow)

func _set_visible(v: bool) -> void:
	_blocker.visible = v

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
	is_active = true
	_set_visible(true)
	EventBus.dialogue_started.emit("")

	for line in lines:
		if line.has("set"):
			GameState.set_flag(line.set)
		if line.has("give"):
			GameState.give_item(line.give)
		if not line.has("text"):
			continue

		var speaker: String = line.get("speaker", "")
		_name_label.text = speaker
		_name_label.visible = speaker != ""
		_text_label.text = line.text
		# Narration is drawn in a softer color
		_text_label.add_theme_color_override("font_color",
			Color(0.93, 0.9, 0.84) if speaker != "" else Color(0.75, 0.74, 0.8))
		_text_label.visible_characters = 0
		_chars = 0.0
		_typing = true
		_arrow.visible = false
		_accept_after_msec = Time.get_ticks_msec() + 150
		await _advanced

	_set_visible(false)
	await get_tree().process_frame
	is_active = false
	EventBus.dialogue_ended.emit()

func _process(delta: float) -> void:
	if not _typing:
		if is_active:
			_arrow.modulate.a = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 150.0)
		return
	_chars += delta * CHARS_PER_SECOND
	_text_label.visible_characters = int(_chars)
	if _text_label.visible_characters >= _text_label.get_total_character_count():
		_finish_typing()

func _finish_typing() -> void:
	_typing = false
	_text_label.visible_characters = -1
	_arrow.visible = true

func _input(event: InputEvent) -> void:
	if not is_active or not _blocker.visible:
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
