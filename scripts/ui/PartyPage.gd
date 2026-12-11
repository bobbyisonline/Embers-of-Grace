extends VBoxContainer

## Party page of the in-game menu: one companion at a time, with their stats and
## what they carry. Choose a slot, then something from the pack to put in it. The
## change is immediate, in battle too. Q / E (or the tabs) switch companion.

const SLOT_NAMES := {"weapon": "Weapon", "armor": "Armor", "charm": "Charm"}

var _members: Array = []
var _index: int = 0
var _tabs: HBoxContainer
var _body: HBoxContainer
var _stat_values: Dictionary = {}   # stat -> [value Label, change Label]
var _slot_buttons: Dictionary = {}  # slot -> Button
var _options: VBoxContainer
var _options_title: Label
var _desc: Label
var _slot: String = "weapon"
var _weapon_label: Label

func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_members = GameState.party()
	var head := HBoxContainer.new()
	add_child(head)
	head.add_child(MenuStyle.heading("Party"))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	head.add_child(_tabs)
	add_child(MenuStyle.rule())
	_body = HBoxContainer.new()
	_body.add_theme_constant_override("separation", 28)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_body)
	var hint := "Q / E: change companion" if _members.size() > 1 else ""
	if get_tree().current_scene and "config" in get_tree().current_scene:
		hint += ("     " if hint != "" else "") + "In battle, changes take effect at once."
	add_child(MenuStyle.label(hint, 14, MenuStyle.MUTED))
	_build_tabs()
	_show_member(0)
	# Keep the page true if gear changes some other way
	GameState.equipment_changed.connect(func(_u): if is_inside_tree(): _refresh())

func focus_first() -> void:
	_slot_buttons.weapon.grab_focus()

## Step back from the item list to the slots
func back() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	if focus and _options.is_ancestor_of(focus):
		_slot_buttons[_slot].grab_focus()
		return true
	return false

func cycle(dir: int) -> void:
	if _members.size() > 1:
		_show_member(posmod(_index + dir, _members.size()))
		focus_first()

# --- Building --------------------------------------------------------------

func _build_tabs() -> void:
	for i in _members.size():
		var m: Dictionary = _members[i]
		var b := MenuStyle.button(GameState.unit_template(m.unit).get("name", m.unit), 19)
		b.pressed.connect(func():
			_show_member(i)
			focus_first())
		_tabs.add_child(b)

func _show_member(i: int) -> void:
	_index = i
	for t in _tabs.get_child_count():
		MenuStyle.set_current(_tabs.get_child(t), t == i)
	MenuStyle.clear(_body)
	_stat_values.clear()
	_slot_buttons.clear()
	var m: Dictionary = _members[i]
	var t := GameState.unit_template(m.unit)

	# Left: portrait, name and stats
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left.custom_minimum_size.x = 290
	_body.add_child(left)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	left.add_child(top)
	var frame := MenuStyle.panel(3)
	top.add_child(frame)
	var pic := TextureRect.new()
	pic.texture = PortraitArt.get_portrait(m.portrait)
	pic.custom_minimum_size = Vector2(120, 120)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.add_child(pic)
	var names := VBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(names)
	names.add_child(MenuStyle.label(t.get("name", m.unit), 30, MenuStyle.GOLD, true))
	names.add_child(MenuStyle.label(m.get("title", ""), 17, MenuStyle.MUTED, true))
	_weapon_label = MenuStyle.label("", 16, MenuStyle.TEXT)
	names.add_child(_weapon_label)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 3)
	left.add_child(grid)
	var shown := ["hp", "str", "def", "spd", "faith", "move", "range", "crit", "dodge"]
	if t.has("grace"):
		shown.insert(5, "grace")
	for stat in shown:
		var nm := MenuStyle.label("Grace" if stat == "grace" else GameState.STAT_NAMES[stat], 18, MenuStyle.TEXT)
		nm.custom_minimum_size.x = 110
		grid.add_child(nm)
		var val := MenuStyle.label("", 18, MenuStyle.GOLD)
		val.custom_minimum_size.x = 50
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(val)
		var change := MenuStyle.label("", 17, MenuStyle.MUTED)
		change.custom_minimum_size.x = 50
		grid.add_child(change)
		_stat_values[stat] = [val, change]

	# Right: the three slots, what could go in the chosen one, and a description
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(right)
	right.add_child(MenuStyle.label("Equipment", 20, MenuStyle.GOLD, true))
	for slot in GameState.SLOTS:
		var b := MenuStyle.button("", 19, false)
		b.clip_text = true
		right.add_child(b)
		_slot_buttons[slot] = b
		b.focus_entered.connect(func(): _choose_slot(slot))
		b.pressed.connect(func(): _enter_options())
	right.add_child(MenuStyle.rule())
	_options_title = MenuStyle.label("", 16, MenuStyle.MUTED)
	right.add_child(_options_title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 150
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_options = VBoxContainer.new()
	_options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_options)
	var desc_panel := MenuStyle.panel(12, Color(0.12, 0.09, 0.07, 0.9))
	desc_panel.custom_minimum_size.y = 96
	right.add_child(desc_panel)
	_desc = MenuStyle.wrapped("", 16, MenuStyle.TEXT)
	desc_panel.add_child(_desc)

	_refresh()
	_choose_slot(_slot)

func _unit() -> String:
	return _members[_index].unit

# --- Showing ---------------------------------------------------------------

func _refresh() -> void:
	var gear := GameState.equipped(_unit())
	for slot in GameState.SLOTS:
		var id: String = gear[slot]
		_slot_buttons[slot].text = "%s:   %s" % [SLOT_NAMES[slot], GameState.item_name(id) if id != "" else "(nothing)"]
	var t := GameState.unit_template(_unit())
	_weapon_label.text = "%s, range %d" % [str(t.get("weapon", "")).capitalize(), int(t.get("range", 1))]
	_show_stats(null)

## Stats as they are, or (with a preview gear set) the change it would make
func _show_stats(preview) -> void:
	var now := GameState.unit_template(_unit())
	var then := GameState.unit_template(_unit(), preview) if preview != null else now
	for stat in _stat_values:
		var cur := int(now.get(stat, 0))
		var new := int(then.get(stat, 0))
		var labels: Array = _stat_values[stat]
		labels[0].text = str(new)
		labels[0].add_theme_color_override("font_color", MenuStyle.GOLD if new == cur else MenuStyle.delta_color(new - cur))
		labels[1].text = "" if new == cur else "(%s)" % MenuStyle.delta_text(new - cur)
		labels[1].add_theme_color_override("font_color", MenuStyle.delta_color(new - cur))

func _choose_slot(slot: String) -> void:
	_slot = slot
	var gear := GameState.equipped(_unit())
	_describe(gear[slot])
	_show_stats(null)
	MenuStyle.clear(_options)
	var choices: Array = GameState.equippable(_unit(), slot)
	if slot != "weapon" and gear[slot] != "":
		choices.append("")
	_options_title.text = "Nothing in the pack fits this slot." if choices.is_empty() \
		else "In the pack (Enter to choose):"
	for id in choices:
		var label: String = "Take it off" if id == "" else GameState.item_name(id)
		if id != "" and GameState.item_count(id) > 1:
			label += "  x%d" % GameState.item_count(id)
		var b := MenuStyle.button(label, 18, false)
		_options.add_child(b)
		b.focus_entered.connect(func():
			var preview: Dictionary = gear.duplicate()
			preview[slot] = id
			_show_stats(preview)
			_describe(id if id != "" else gear[slot], id == ""))
		b.pressed.connect(func(): _equip(id))

func _enter_options() -> void:
	if _options.get_child_count() > 0:
		_options.get_child(0).grab_focus()

func _equip(id: String) -> void:
	GameState.equip(_unit(), _slot, id)
	_refresh()
	var slot := _slot
	_choose_slot(slot)
	_slot_buttons[slot].grab_focus()

func _describe(id: String, removing: bool = false) -> void:
	if id == "":
		_desc.text = "Nothing worn here."
		return
	var def := GameState.item_def(id)
	var bits: Array = []
	var bonus: Dictionary = def.get("bonus", {})
	for stat in GameState.STAT_KEYS:
		if bonus.has(stat):
			bits.append("%s %s" % [GameState.STAT_NAMES[stat], MenuStyle.delta_text(int(bonus[stat]))])
	if def.has("type"):
		bits.push_front("%s, range %d" % [str(def.type).capitalize(), int(def.get("range", 1))])
	var line: String = def.get("name", id) + ("   (back to the pack)" if removing else "")
	if not bits.is_empty():
		line += "\n" + ",  ".join(bits)
	_desc.text = line + "\n" + def.get("text", "")
