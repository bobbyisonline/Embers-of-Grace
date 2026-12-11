extends VBoxContainer

## Items page of the in-game menu. Everything carried sits in the pockets of a leather
## satchel, as pictures: supplies first, then spare gear, then keepsakes. Beside it, a card
## about whatever is pointed at or chosen, and what each companion is wearing.
##
## Pointing at a pocket only shows it on the card; nothing moves or changes. The words on
## the satchel's flap fade out what isn't of that sort, leaving every pocket where it was.

const FILTERS := [["", "All"], ["consumable", "Supplies"], ["gear", "Gear"], ["key", "Keepsakes"]]
const COLUMNS := 6
const POCKETS := 36       # at least this many, so the satchel looks the same however full
const POCKET := 54        # 18 art pixels; the 16 px picture shows at 3x inside it
const POCKET_GAP := 3
const BAG := Vector2i(125, 152)   # the satchel, in art pixels (3 screen pixels each)
const BAG_FLAP := 20
const PICTURE := 6        # the card's picture, at 6x

var _filter: String = ""
var _filter_buttons: Array = []
var _grid: GridContainer
var _pockets: Array = []          # Buttons, in order
var _worn: Array = []             # the Buttons showing worn gear
var _hovered: Button = null

var _picture: TextureRect
var _title: Label
var _meta: Label
var _stats: Label
var _text: Label
var _hint: Label

func _ready() -> void:
	add_theme_constant_override("separation", 10)
	add_child(MenuStyle.heading("Items"))
	add_child(MenuStyle.rule())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(row)
	row.add_child(_build_bag())
	row.add_child(_build_card())
	_fill()

func focus_first() -> void:
	for b in _pockets:
		if b.focus_mode != Control.FOCUS_NONE:
			b.grab_focus()
			return

# --- Building --------------------------------------------------------------

## The satchel: its flap stamped with the filters, its pockets below
func _build_bag() -> Control:
	var bag := Control.new()
	bag.custom_minimum_size = Vector2(BAG * PaperArt.S)
	bag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var art := TextureRect.new()
	art.texture = PaperArt.satchel(BAG.x, BAG.y, BAG_FLAP)
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bag.add_child(art)
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 6)
	filters.alignment = BoxContainer.ALIGNMENT_CENTER
	filters.position = Vector2(0, 31)
	filters.size = Vector2(BAG.x * PaperArt.S, 26)
	bag.add_child(filters)
	for f in FILTERS:
		var fb := MenuStyle.spine_button(f[1], 16)
		fb.icon = null
		fb.focus_mode = Control.FOCUS_NONE
		fb.pressed.connect(_set_filter.bind(f[0]))
		filters.add_child(fb)
		_filter_buttons.append([f[0], fb])
	var grid_w := COLUMNS * POCKET + (COLUMNS - 1) * POCKET_GAP
	var rows := POCKETS / COLUMNS
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.position = Vector2((BAG.x * PaperArt.S - grid_w) / 2, PaperArt.satchel_clear_row(BAG_FLAP) * PaperArt.S)
	scroll.size = Vector2(grid_w + 2, rows * POCKET + (rows - 1) * POCKET_GAP + 2)
	bag.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", POCKET_GAP)
	_grid.add_theme_constant_override("v_separation", POCKET_GAP)
	scroll.add_child(_grid)
	return bag

## The card: a large picture of the item beside its name, what it is, and what it does;
## under that, what each companion is wearing
func _build_card() -> Control:
	var side := VBoxContainer.new()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 10)
	var card := MenuStyle.inset(12)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(card)
	var cbox := VBoxContainer.new()
	cbox.add_theme_constant_override("separation", 6)
	card.add_child(cbox)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	cbox.add_child(top)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", PaperArt.pocket())
	frame.custom_minimum_size = Vector2.ONE * (ItemIcons.SIZE * PICTURE + 12)
	top.add_child(frame)
	_picture = TextureRect.new()
	_picture.custom_minimum_size = Vector2.ONE * ItemIcons.SIZE * PICTURE
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_picture.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.add_child(_picture)
	var names := VBoxContainer.new()
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.add_theme_constant_override("separation", 2)
	top.add_child(names)
	_title = MenuStyle.label("", 24, MenuStyle.INK)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	names.add_child(_title)
	_meta = MenuStyle.label("", 15, MenuStyle.MUTED)
	names.add_child(_meta)
	_stats = MenuStyle.wrapped("", 16, MenuStyle.INK)
	_stats.custom_minimum_size.x = 200
	names.add_child(_stats)
	_text = MenuStyle.wrapped("", 17, MenuStyle.TEXT)
	cbox.add_child(_text)
	_hint = MenuStyle.wrapped("", 15, MenuStyle.RUBRIC)
	cbox.add_child(_hint)

	side.add_child(MenuStyle.label("Being worn", 16, MenuStyle.MUTED))
	var worn := GridContainer.new()
	worn.columns = 4
	worn.add_theme_constant_override("h_separation", POCKET_GAP)
	worn.add_theme_constant_override("v_separation", POCKET_GAP)
	side.add_child(worn)
	for m in GameState.party():
		var who := MenuStyle.label(GameState.unit_template(m.unit).get("name", m.unit), 18, MenuStyle.INK)
		who.custom_minimum_size.x = 90
		worn.add_child(who)
		var gear := GameState.equipped(m.unit)
		for slot in GameState.SLOTS:
			var b := _pocket()
			b.focus_mode = Control.FOCUS_NONE
			b.set_meta("who", who.text)
			MenuStyle.set_pocket(b, gear[slot])
			if gear[slot] == "":
				b.icon = ItemIcons.ghost(slot, MenuStyle.INK)
			worn.add_child(b)
			_worn.append(b)
	return side

## A pocket that shows its item on the card when pointed at or chosen
func _pocket() -> Button:
	var b := MenuStyle.pocket_button(POCKET)
	b.mouse_entered.connect(func():
		_hovered = b
		_show(b))
	b.mouse_exited.connect(func():
		if _hovered == b:
			_hovered = null
		_show(_current()))
	b.focus_entered.connect(func(): _show(b))
	return b

# --- Showing ---------------------------------------------------------------

## What's carried, in the order it sits in the satchel: supplies, spare gear (by slot,
## best first), keepsakes
func _fill() -> void:
	var entries: Array = []
	for id in GameState.inventory:
		if GameState.inventory[id] > 0:
			entries.append(id)
	# Keepsakes are story items: they show while their condition holds
	var items: Dictionary = GameState.load_json(GameState.ITEMS_PATH)
	for id in items:
		if id.begins_with("_") or items[id].get("kind") != "key":
			continue
		if items[id].has("if") and GameState.check(items[id]["if"]) and not GameState.inventory.has(id):
			entries.append(id)
	var order := ["consumable"] + GameState.SLOTS + ["key"]
	var qualities: Array = GameState.QUALITIES.keys()
	var key := func(id: String) -> Array:
		var kind: String = GameState.item_def(id).get("kind", "consumable")
		return [order.find(kind), -qualities.find(GameState.item_def(id).get("quality", "plain")), GameState.item_name(id)]
	entries.sort_custom(func(a, b):
		var ka: Array = key.call(a)
		var kb: Array = key.call(b)
		for k in 3:
			if ka[k] != kb[k]:
				return ka[k] < kb[k]
		return false)
	var count := maxi(POCKETS, int(ceil(entries.size() / float(COLUMNS))) * COLUMNS)
	for i in count:
		var b := _pocket()
		b.set_meta("id", entries[i] if i < entries.size() else "")
		_grid.add_child(b)
		_pockets.append(b)
	_refresh()
	if entries.is_empty():
		_card("")
		_title.text = "The pack is empty."

func _set_filter(f: String) -> void:
	_filter = f
	_refresh()

func _group(id: String) -> String:
	var kind: String = GameState.item_def(id).get("kind", "consumable")
	return "gear" if GameState.SLOTS.has(kind) else kind

## Fill the pockets, fading what the flap's filter leaves out. Nothing changes place.
func _refresh() -> void:
	for f in _filter_buttons:
		MenuStyle.set_current(f[1], f[0] == _filter)
	for i in _pockets.size():
		var b: Button = _pockets[i]
		var id: String = b.get_meta("id")
		var fits := id != "" and (_filter == "" or _group(id) == _filter)
		MenuStyle.set_pocket(b, id, GameState.inventory.get(id, 1) if id != "" else 0, 1.0 if fits or id == "" else 0.2)
		b.focus_mode = Control.FOCUS_ALL if fits else Control.FOCUS_NONE
		if b.has_focus() and not fits:
			_focus_near(i)
	_show(_current())

func _focus_near(i: int) -> void:
	for d in range(1, _pockets.size()):
		for j in [i + d, i - d]:
			if j >= 0 and j < _pockets.size() and _pockets[j].focus_mode != Control.FOCUS_NONE:
				_pockets[j].grab_focus()
				return
	_pockets[i].release_focus()

## The pocket under the hand, else the chosen one
func _current() -> Button:
	if _hovered and is_instance_valid(_hovered):
		return _hovered
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focus is Button and _pockets.has(focus):
		return focus
	return null

func _show(b) -> void:
	if b == null or b.get_meta("item", "") == "":
		_card("")
		return
	var id: String = b.get_meta("item")
	var def := GameState.item_def(id)
	var hint := ""
	if b.has_meta("who"):
		hint = "Worn by %s." % b.get_meta("who")
	elif def.has("users"):
		var names: Array = def.users.map(func(u): return GameState.unit_template(u).get("name", u))
		hint = "%s can use this. Put it on from the Party page." % _join_names(names)
	_card(id, hint)

func _join_names(names: Array) -> String:
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " and " + names[-1]

func _card(id: String, hint: String = "") -> void:
	if id == "":
		_picture.texture = null
		_title.text = "Point at something in the satchel."
		_title.add_theme_color_override("font_color", MenuStyle.MUTED)
		_title.add_theme_font_size_override("font_size", 18)
		_meta.text = ""
		_stats.text = ""
		_text.text = ""
		_hint.text = ""
		return
	var def := GameState.item_def(id)
	_picture.texture = ItemIcons.icon(id)
	_title.text = def.get("name", id)
	_title.add_theme_font_size_override("font_size", 24)
	var kind: String = def.get("kind", "consumable")
	if GameState.SLOTS.has(kind):
		var q: Array = GameState.item_quality(id)
		_title.add_theme_color_override("font_color", q[1])
		_meta.text = "%s %s" % [q[0], str(def.get("type", "weapon")).to_lower() if kind == "weapon" else kind]
	else:
		_title.add_theme_color_override("font_color", MenuStyle.INK)
		_meta.text = {"consumable": "Supply", "key": "Keepsake"}.get(kind, kind.capitalize())
		var n: int = GameState.inventory.get(id, 0)
		if n > 1:
			_meta.text += ",  %d carried" % n
	_stats.text = "  ·  ".join(GameState.item_stat_bits(id))
	_text.text = def.get("text", "")
	_hint.text = hint
