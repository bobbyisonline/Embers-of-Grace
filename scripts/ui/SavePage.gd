extends VBoxContainer

## Save / load slots, for the in-game menu and the title screen. One autosave
## (written whenever you arrive somewhere) and three slots of your own.
## Overwriting a save, or loading over a game in progress, asks for a second press.

signal saved
signal loading_started

var saving: bool = true
var show_heading: bool = true

var _rows: VBoxContainer
var _note: Label
var _armed: int = -1   # slot waiting for its confirming press

func _ready() -> void:
	add_theme_constant_override("separation", 12)
	if show_heading:
		add_child(MenuStyle.heading("Save Game" if saving else "Load Game"))
		add_child(MenuStyle.rule())
	_note = MenuStyle.wrapped("", 16, MenuStyle.MUTED)
	add_child(_note)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 8)
	add_child(_rows)
	_fill()

func focus_first() -> void:
	for b in _rows.get_children():
		if b is Button and not b.disabled:
			b.grab_focus()
			return

func _fill() -> void:
	MenuStyle.clear(_rows)
	var can := GameState.can_save()
	if saving:
		_note.text = "Choose a slot." if can else GameState.save_blocked_reason()
	else:
		_note.text = "The autosave is made each time you arrive somewhere new."
	var slots: Array = range(1, GameState.SAVE_SLOTS + 1)
	if not saving:
		slots.push_front(GameState.AUTOSAVE_SLOT)
	for slot in slots:
		var data := GameState.read_save(slot)
		var b := _slot_button(slot, data)
		b.disabled = (saving and not can) or (not saving and data.is_empty())
		_rows.add_child(b)

func _slot_button(slot: int, data: Dictionary) -> Button:
	var b := MenuStyle.button("", 19, false)
	b.custom_minimum_size.y = 74
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var slot_name := "Autosave" if slot == GameState.AUTOSAVE_SLOT else "Slot %d" % slot
	if data.is_empty():
		b.text = "%s\n      Empty" % slot_name
	else:
		b.text = "%s   ·   %s\n      %s   ·   %s   ·   %s" % [slot_name, data.get("chapter", ""), data.get("place", ""),
			GameState.format_time(float(data.get("play_seconds", 0))), str(data.get("saved_at", "")).substr(0, 16)]
		# Small portraits of who was travelling
		var faces := HBoxContainer.new()
		faces.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		faces.offset_left = -150
		faces.offset_right = -12
		faces.offset_top = -22
		faces.offset_bottom = 22
		faces.alignment = BoxContainer.ALIGNMENT_END
		faces.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for unit in data.get("party", []):
			var m := GameState.party_member(unit)
			if m.is_empty():
				continue
			var face := TextureRect.new()
			face.texture = PortraitArt.get_portrait(m.portrait)
			face.custom_minimum_size = Vector2(44, 44)
			face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			face.mouse_filter = Control.MOUSE_FILTER_IGNORE
			faces.add_child(face)
		b.add_child(faces)
	b.pressed.connect(_on_pressed.bind(slot, b, data))
	b.focus_exited.connect(func():
		if _armed == slot:
			_armed = -1
			_fill_note())
	return b

func _fill_note() -> void:
	if saving:
		_note.text = "Choose a slot." if GameState.can_save() else GameState.save_blocked_reason()
	else:
		_note.text = "The autosave is made each time you arrive somewhere new."

func _on_pressed(slot: int, b: Button, data: Dictionary) -> void:
	if saving:
		if not data.is_empty() and _armed != slot:
			_armed = slot
			_note.text = "Press again to write over this save."
			return
		if GameState.save_game(slot):
			_armed = -1
			_fill()
			_note.text = "Saved."
			saved.emit()
			_rows.get_child(slot - 1).grab_focus()
	else:
		if GameState.in_game and _armed != slot:
			_armed = slot
			_note.text = "Press again to load. Anything since your last save will be lost."
			return
		loading_started.emit()
		GameState.load_game(slot)
