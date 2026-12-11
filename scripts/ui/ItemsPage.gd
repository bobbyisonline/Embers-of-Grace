extends VBoxContainer

## Items page of the in-game menu: supplies, spare gear in the pack, what each
## companion is wearing, and keepsakes. Pick one to read about it.

const GROUPS := [["consumable", "Supplies"], ["gear", "In the pack"], ["worn", "Being worn"], ["key", "Keepsakes"]]

var _list: VBoxContainer
var _title: Label
var _desc: Label
var _first: Button

func _ready() -> void:
	add_theme_constant_override("separation", 12)
	add_child(MenuStyle.heading("Items"))
	add_child(MenuStyle.rule())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(row)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 380
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 10)
	row.add_child(detail)
	_title = MenuStyle.label("", 26, MenuStyle.GOLD, true)
	detail.add_child(_title)
	_desc = MenuStyle.wrapped("", 18)
	detail.add_child(_desc)
	_fill()

func focus_first() -> void:
	if _first:
		_first.grab_focus()

func _fill() -> void:
	var groups := {}
	for g in GROUPS:
		groups[g[0]] = []
	for id in GameState.inventory:
		if GameState.inventory[id] <= 0:
			continue
		var kind: String = GameState.item_def(id).get("kind", "consumable")
		groups["gear" if GameState.SLOTS.has(kind) else kind].append({"id": id, "count": GameState.inventory[id]})
	for m in GameState.party():
		var gear := GameState.equipped(m.unit)
		for slot in GameState.SLOTS:
			if gear[slot] != "":
				groups.worn.append({"id": gear[slot], "who": GameState.unit_template(m.unit).get("name", m.unit)})
	# Keepsakes are story items: they show while their condition holds
	var items: Dictionary = GameState.load_json(GameState.ITEMS_PATH)
	for id in items:
		if id.begins_with("_") or items[id].get("kind") != "key":
			continue
		if items[id].has("if") and GameState.check(items[id]["if"]) and not GameState.inventory.has(id):
			groups.key.append({"id": id})

	var any := false
	for g in GROUPS:
		var entries: Array = groups[g[0]]
		if entries.is_empty():
			continue
		any = true
		var head := MenuStyle.label(g[1], 16, MenuStyle.MUTED, true)
		_list.add_child(head)
		for e in entries:
			var text := GameState.item_name(e.id)
			if e.get("count", 1) > 1:
				text += "  x%d" % e.count
			if e.has("who"):
				text += "  (%s)" % e.who
			var b := MenuStyle.button(text, 19, false)
			if GameState.SLOTS.has(GameState.item_def(e.id).get("kind", "")):
				b.add_theme_color_override("font_color", GameState.item_quality(e.id)[1])
			_list.add_child(b)
			b.focus_entered.connect(_describe.bind(e))
			if _first == null:
				_first = b
				_describe(e)
	if not any:
		_title.text = "The pack is empty."

func _describe(e: Dictionary) -> void:
	var def := GameState.item_def(e.id)
	_title.text = def.get("name", e.id)
	var lines: Array = [def.get("text", "")]
	var bits: Array = GameState.item_stat_bits(e.id)
	if GameState.SLOTS.has(def.get("kind", "")):
		var q: Array = GameState.item_quality(e.id)
		bits.push_front("%s %s" % [q[0], def.get("kind", "")])
	if not bits.is_empty():
		lines.append("  ·  ".join(bits))
	if def.has("users"):
		var names: Array = def.users.map(func(u): return GameState.unit_template(u).get("name", u))
		lines.append("Can be used by: " + ", ".join(names) + ". Equip it from the Party page.")
	_desc.text = "\n\n".join(lines)
