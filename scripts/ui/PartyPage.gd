extends VBoxContainer

## Party page of the in-game menu, laid out like a paper doll. One companion at a time:
## their stats on the left, their figure in the middle with the three slots beside it,
## and the pack on the right, drawn as a satchel of pockets.
##
## Point at anything in the pack to see it on them: the figure changes and the stats show
## what it would do. Click it (or Enter) to put it on; what it replaces goes back in the pack.
## Click a slot to show only what fits it, and click it again to take the item off.
## Each thing keeps its pocket: what you take off goes into the pocket of what you put on,
## so nothing in the satchel moves about.
## Pointing never changes anything by itself. Q / E (or the tabs) switch companion.

const SLOT_NAMES := {"weapon": "Weapon", "armor": "Armor", "charm": "Charm"}
const FILTERS := [["", "All"], ["weapon", "Weapons"], ["armor", "Armor"], ["charm", "Charms"]]
const SLOT_TILE := 66     # a slot beside the figure; the 16 px icon shows at 3x inside it
const COLUMNS := 4
const POCKETS := 24       # at least this many, so the satchel looks the same however full
const POCKET := 54        # 18 art pixels
const POCKET_GAP := 3
const BAG := Vector2i(90, 152)   # the satchel, in art pixels (3 screen pixels each)
const BAG_FLAP := 20

## Which pocket holds what ("" for empty). Kept between visits so things stay put.
static var _pockets: Array = []

const PLATE := Vector2i(38, 44)     # the painted plate the figure stands on, in sprite pixels
const PLATE_SCALE := 5
static var _plates: Dictionary = {}

var _members: Array = []
var _index: int = 0
var _tabs: HBoxContainer
var _body: HBoxContainer
var _stat_values: Dictionary = {}   # stat -> [value Label, change Label]
var _weapon_label: Label
var _figure: TextureRect
var _figure_look: Dictionary = {}
var _figure_frame: int = -1
var _time: float = 0.0

var _slot_tiles: Dictionary = {}    # slot -> Button
var _filter_buttons: Array = []
var _grid: GridContainer
var _pocket_buttons: Array = []
var _filter: String = ""
var _hovered: Button = null

var _d_title: Label
var _d_meta: Label
var _d_stats: Label
var _d_text: Label
var _d_hint: Label
var _d_compare: Label

func _ready() -> void:
	add_theme_constant_override("separation", 10)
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
	_body.add_theme_constant_override("separation", 18)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_body)
	var hint := "Click an item to equip it. Click a slot to see what fits; click it again to take it off."
	if _members.size() > 1:
		hint += "   Q / E: companion"
	add_child(MenuStyle.label(hint, 14, MenuStyle.MUTED))
	_build_tabs()
	_show_member(0)
	# Keep the page true if gear changes some other way
	GameState.equipment_changed.connect(func(_u): if is_inside_tree(): _refresh())

func focus_first() -> void:
	for b in _pocket_buttons:
		if b.focus_mode != Control.FOCUS_NONE:
			b.grab_focus()
			return
	_slot_tiles.weapon.grab_focus()

## Step back from the pack to the slots
func back() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	if focus and _grid.is_ancestor_of(focus):
		_slot_tiles[_filter if _filter != "" else "weapon"].grab_focus()
		return true
	return false

func cycle(dir: int) -> void:
	if _members.size() > 1:
		_show_member(posmod(_index + dir, _members.size()))
		focus_first()

func _unit() -> String:
	return _members[_index].unit

# --- Building --------------------------------------------------------------

func _build_tabs() -> void:
	for i in _members.size():
		var m: Dictionary = _members[i]
		var b := MenuStyle.button(GameState.unit_template(m.unit).get("name", m.unit), 19, true, false)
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
	_slot_tiles.clear()
	_filter_buttons.clear()
	_pocket_buttons.clear()
	_hovered = null
	var m: Dictionary = _members[i]
	var t := GameState.unit_template(m.unit)

	# Left: who they are and what they can do
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	left.custom_minimum_size.x = 168
	_body.add_child(left)
	left.add_child(MenuStyle.label(t.get("name", m.unit), 28, MenuStyle.GOLD))
	left.add_child(MenuStyle.label(m.get("title", ""), 15, MenuStyle.MUTED))
	left.add_child(MenuStyle.rule())
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 0)
	left.add_child(grid)
	var shown := ["hp", "str", "might", "def", "faith", "move", "range", "crit", "dodge"]
	if t.has("grace"):
		shown.insert(5, "grace")
	for stat in shown:
		var nm := MenuStyle.label("Grace" if stat == "grace" else GameState.STAT_NAMES[stat], 16, MenuStyle.TEXT)
		nm.custom_minimum_size.x = 76
		grid.add_child(nm)
		var val := MenuStyle.label("", 16, MenuStyle.INK)
		val.custom_minimum_size.x = 26
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(val)
		var change := MenuStyle.label("", 15, MenuStyle.MUTED)
		change.custom_minimum_size.x = 44
		grid.add_child(change)
		_stat_values[stat] = [val, change]
	left.add_child(MenuStyle.rule())
	_weapon_label = MenuStyle.wrapped("", 15, MenuStyle.TEXT)
	left.add_child(_weapon_label)

	# Middle: the figure between its slots, and a card about whatever is being looked at
	var middle := VBoxContainer.new()
	middle.add_theme_constant_override("separation", 10)
	middle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(middle)
	var doll := HBoxContainer.new()
	doll.alignment = BoxContainer.ALIGNMENT_CENTER
	doll.add_theme_constant_override("separation", 8)
	middle.add_child(doll)
	var left_slots := VBoxContainer.new()
	left_slots.alignment = BoxContainer.ALIGNMENT_CENTER
	doll.add_child(left_slots)
	left_slots.add_child(_slot("weapon"))
	var frame := MenuStyle.inset(3)
	doll.add_child(frame)
	_figure = TextureRect.new()
	_figure.custom_minimum_size = Vector2(PLATE * PLATE_SCALE)
	_figure.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_figure.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	frame.add_child(_figure)
	_figure_look = {}
	_figure_frame = -1
	var right_slots := VBoxContainer.new()
	right_slots.alignment = BoxContainer.ALIGNMENT_CENTER
	right_slots.add_theme_constant_override("separation", 14)
	doll.add_child(right_slots)
	right_slots.add_child(_slot("armor"))
	right_slots.add_child(_slot("charm"))

	var card := MenuStyle.inset(10)
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_child(card)
	var cbox := VBoxContainer.new()
	cbox.add_theme_constant_override("separation", 2)
	card.add_child(cbox)
	_d_title = MenuStyle.label("", 20, MenuStyle.INK)
	_d_title.clip_text = true
	_d_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cbox.add_child(_d_title)
	_d_meta = MenuStyle.label("", 14, MenuStyle.MUTED)
	cbox.add_child(_d_meta)
	_d_stats = MenuStyle.wrapped("", 15, MenuStyle.INK)
	cbox.add_child(_d_stats)
	_d_text = MenuStyle.wrapped("", 15, MenuStyle.TEXT)
	cbox.add_child(_d_text)
	_d_hint = MenuStyle.wrapped("", 14, MenuStyle.RUBRIC)
	cbox.add_child(_d_hint)
	cbox.add_child(MenuStyle.rule())
	_d_compare = MenuStyle.wrapped("", 14, MenuStyle.MUTED)
	cbox.add_child(_d_compare)
	for l in [_d_stats, _d_text, _d_hint, _d_compare]:
		l.custom_minimum_size.x = 300

	# Right: the satchel, its flap stamped with the filters, its pockets below
	var bag := Control.new()
	bag.custom_minimum_size = Vector2(BAG * PaperArt.S)
	bag.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_body.add_child(bag)
	var art := TextureRect.new()
	art.texture = PaperArt.satchel(BAG.x, BAG.y, BAG_FLAP)
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bag.add_child(art)
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation", 0)
	filters.alignment = BoxContainer.ALIGNMENT_CENTER
	filters.position = Vector2(0, 31)
	filters.size = Vector2(BAG.x * PaperArt.S, 26)
	bag.add_child(filters)
	for f in FILTERS:
		var fb := MenuStyle.spine_button(f[1], 15)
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

	_refresh()

## A slot beside the figure: the worn item's picture, or a faint drawing of what goes there
func _slot(slot: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var b := _tile_button(SLOT_TILE)
	b.set_meta("slot", slot)
	b.mouse_entered.connect(func():
		_hovered = b
		_look_at(b))
	b.mouse_exited.connect(_unhover.bind(b))
	b.focus_entered.connect(_look_at.bind(b))
	b.pressed.connect(_slot_pressed.bind(slot))
	box.add_child(b)
	var name := MenuStyle.label(SLOT_NAMES[slot], 14, MenuStyle.MUTED)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(name)
	_slot_tiles[slot] = b
	return box

## A square pocket on the page holding one item's picture
func _tile_button(size: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(size, size)
	b.focus_mode = Control.FOCUS_ALL
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var pad := (size - ItemIcons.SIZE * 3) / 2
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var s := StyleBoxFlat.new()
		s.bg_color = Color(0.35, 0.25, 0.12, 0.13 if state in ["normal", "disabled", "focus"] else 0.22)
		s.border_color = Color(MenuStyle.RULE, 0.7)
		s.set_border_width_all(1)
		if state == "hover" or state == "hover_pressed":
			s.border_color = MenuStyle.INK
			s.set_border_width_all(2)
		if state == "focus":
			s.bg_color = Color(0, 0, 0, 0)
			s.border_color = MenuStyle.RUBRIC
			s.set_border_width_all(3)
		s.set_content_margin_all(pad)
		b.add_theme_stylebox_override(state, s)
	for c in ["icon_normal_color", "icon_hover_color", "icon_focus_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(c, Color.WHITE)
	b.draw.connect(_draw_tile.bind(b))
	return b

## A pocket in the satchel. Its picture is set by _fill_grid; an empty pocket can't be chosen.
func _pocket_button() -> Button:
	var b := MenuStyle.pocket_button(POCKET)
	b.mouse_entered.connect(func():
		_hovered = b
		_look_at(b))
	b.mouse_exited.connect(_unhover.bind(b))
	b.focus_entered.connect(_look_at.bind(b))
	b.pressed.connect(func():
		var id: String = b.get_meta("item", "")
		if id != "":
			_equip(id))
	return b

## A slot's worn item: quality as a strip along its foot; a frame when it's the chosen filter
func _draw_tile(b: Button) -> void:
	var id: String = b.get_meta("item", "")
	if id != "":
		b.draw_rect(Rect2(3, b.size.y - 6, b.size.x - 6, 3), GameState.item_quality(id)[1])
	if b.has_meta("slot") and b.get_meta("slot") == _filter:
		b.draw_rect(Rect2(-4, -4, b.size.x + 8, b.size.y + 8), Color(MenuStyle.RUBRIC, 0.6), false, 1.0)

# --- Showing ---------------------------------------------------------------

func _refresh() -> void:
	var gear := GameState.equipped(_unit())
	for slot in GameState.SLOTS:
		var b: Button = _slot_tiles[slot]
		var id: String = gear[slot]
		b.set_meta("item", id)
		b.icon = ItemIcons.icon(id) if id != "" else ItemIcons.ghost(slot, MenuStyle.INK)
		b.queue_redraw()
	for f in _filter_buttons:
		MenuStyle.set_current(f[1], f[0] == _filter)
	var t := GameState.unit_template(_unit())
	_weapon_label.text = "Strikes for %d with the %s." % [int(t.get("str", 0)) + int(t.get("might", 0)), t.get("weapon_name", "bare hands")]
	_fill_grid()
	_look_at(_current_target())

## Everything in the pack that could be worn, each in its own pocket. New things go in the
## first empty pocket (best first); what's gone leaves its pocket empty. Nothing else moves.
## What doesn't fit the chosen slot is faded right down; what this companion can't use, partly.
func _fill_grid() -> void:
	_sync_pockets()
	while _pocket_buttons.size() < _pockets.size():
		var nb := _pocket_button()
		_grid.add_child(nb)
		_pocket_buttons.append(nb)
	for i in _pocket_buttons.size():
		var b: Button = _pocket_buttons[i]
		var id: String = _pockets[i] if i < _pockets.size() else ""
		var fits := id != "" and (_filter == "" or GameState.slot_of(id) == _filter)
		var fade := 1.0
		if id != "" and not fits:
			fade = 0.2
		elif id != "" and not GameState.can_equip(_unit(), id):
			fade = 0.45
		MenuStyle.set_pocket(b, id, GameState.item_count(id) if id != "" else 0, fade)
		b.focus_mode = Control.FOCUS_ALL if fits else Control.FOCUS_NONE
		if b.has_focus() and not fits:
			_focus_near(i)

## Move the focus to the nearest pocket that can take it, else to the slots
func _focus_near(i: int) -> void:
	for d in range(1, _pocket_buttons.size()):
		for j in [i + d, i - d]:
			if j >= 0 and j < _pocket_buttons.size() and _pocket_buttons[j].focus_mode != Control.FOCUS_NONE:
				_pocket_buttons[j].grab_focus()
				return
	_slot_tiles[_filter if _filter != "" else "weapon"].grab_focus()

## Bring the pockets up to date with the pack, moving nothing that's still there
static func _sync_pockets() -> void:
	var ids: Array = []
	for id in GameState.inventory:
		if GameState.inventory[id] > 0 and GameState.slot_of(id) != "":
			ids.append(id)
	for i in _pockets.size():
		if _pockets[i] != "" and not ids.has(_pockets[i]):
			_pockets[i] = ""
	var qualities: Array = GameState.QUALITIES.keys()
	ids.sort_custom(func(a, b):
		var ka := [GameState.SLOTS.find(GameState.slot_of(a)), -qualities.find(GameState.item_def(a).get("quality", "plain")), GameState.item_name(a)]
		var kb := [GameState.SLOTS.find(GameState.slot_of(b)), -qualities.find(GameState.item_def(b).get("quality", "plain")), GameState.item_name(b)]
		for k in 3:
			if ka[k] != kb[k]:
				return ka[k] < kb[k]
		return false)
	for id in ids:
		if not _pockets.has(id):
			var free := _pockets.find("")
			if free >= 0:
				_pockets[free] = id
			else:
				_pockets.append(id)
	while _pockets.size() < POCKETS or _pockets.size() % COLUMNS != 0:
		_pockets.append("")

## What the card and figure should show now: the tile under the mouse, else the focused one
func _current_target() -> Button:
	if _hovered and is_instance_valid(_hovered) and not _hovered.is_queued_for_deletion():
		return _hovered
	var focus := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if focus is Button and (focus.has_meta("slot") or (_grid and _grid.is_ancestor_of(focus))):
		return focus
	return null

func _unhover(b: Button) -> void:
	if _hovered == b:
		_hovered = null
	_look_at(_current_target())

## Show a tile's item on the card; a pack item is also tried on the figure and in the stats
func _look_at(b) -> void:
	var gear := GameState.equipped(_unit())
	if b == null or not is_instance_valid(b):
		_show_stats(null)
		_card("")
		_d_compare.text = ""
		return
	var id: String = b.get_meta("item", "")
	if id == "" and not b.has_meta("slot"):
		_look_at(null)
		return
	_d_compare.text = ""
	if b.has_meta("slot"):
		_show_stats(null)
		var slot: String = b.get_meta("slot")
		if id == "":
			_card("", "Nothing worn as %s. Click to see what fits." % SLOT_NAMES[slot].to_lower())
		elif slot == "weapon":
			_card(id, "Worn. Click to see other weapons.")
		elif _filter == slot:
			_card(id, "Worn. Click again to take it off.")
		else:
			_card(id, "Worn. Click to see what else fits; click again to take it off.")
		return
	if GameState.can_equip(_unit(), id):
		var slot := GameState.slot_of(id)
		var preview: Dictionary = gear.duplicate()
		preview[slot] = id
		_show_stats(preview)
		_card(id, "Click to equip.")
		var worn: String = gear[slot]
		if worn == "":
			_d_compare.text = "Nothing is worn as %s now." % SLOT_NAMES[slot].to_lower()
		else:
			_d_compare.text = "In place of the %s:  %s" % [GameState.item_name(worn), "  ·  ".join(GameState.item_stat_bits(worn))]
	else:
		_show_stats(null)
		var users: Array = GameState.item_def(id).get("users", []).map(func(u): return GameState.unit_template(u).get("name", u))
		_card(id, "Only %s can use this." % _join_names(users))

func _join_names(names: Array) -> String:
	if names.size() <= 1:
		return "".join(names)
	return ", ".join(names.slice(0, names.size() - 1)) + " and " + names[-1]

func _card(id: String, hint: String = "") -> void:
	if id == "":
		var who: String = GameState.unit_template(_unit()).get("name", _unit())
		_d_title.text = "Point at something to try it on %s." % who if hint == "" else ""
		_d_title.add_theme_color_override("font_color", MenuStyle.MUTED)
		_d_title.add_theme_font_size_override("font_size", 16)
		_d_meta.text = ""
		_d_stats.text = ""
		_d_text.text = ""
		_d_hint.text = hint
		return
	var def := GameState.item_def(id)
	var q: Array = GameState.item_quality(id)
	_d_title.text = def.get("name", id)
	_d_title.add_theme_color_override("font_color", q[1])
	_d_title.add_theme_font_size_override("font_size", 20)
	var kind: String = def.get("kind", "")
	if kind == "weapon":
		kind = str(def.get("type", "weapon")).to_lower()
	_d_meta.text = "%s %s" % [q[0], kind]
	_d_stats.text = "  ·  ".join(GameState.item_stat_bits(id))
	_d_text.text = def.get("text", "")
	_d_hint.text = hint

## Stats as they are, or (with a preview gear set) the change it would make
func _show_stats(preview) -> void:
	var now := GameState.unit_template(_unit())
	var then := GameState.unit_template(_unit(), preview) if preview != null else now
	_show_figure(preview if preview != null else GameState.equipped(_unit()))
	for stat in _stat_values:
		var cur := int(now.get(stat, 0))
		var new := int(then.get(stat, 0))
		var labels: Array = _stat_values[stat]
		labels[0].text = str(new)
		labels[0].add_theme_color_override("font_color", MenuStyle.INK if new == cur else MenuStyle.delta_color(new - cur))
		labels[1].text = "" if new == cur else "(%s)" % MenuStyle.delta_text(new - cur)
		labels[1].add_theme_color_override("font_color", MenuStyle.delta_color(new - cur))

# --- Changing --------------------------------------------------------------

func _set_filter(slot: String) -> void:
	_filter = slot
	_refresh()

func _slot_pressed(slot: String) -> void:
	var gear := GameState.equipped(_unit())
	if _filter == slot and slot != "weapon" and gear[slot] != "":
		GameState.equip(_unit(), slot, "")
		_refresh()
	else:
		_set_filter(slot)
	_slot_tiles[slot].grab_focus()

func _equip(id: String) -> void:
	if not GameState.can_equip(_unit(), id):
		return
	var slot := GameState.slot_of(id)
	var old: String = GameState.equipped(_unit())[slot]
	var pocket := _pockets.find(id)
	if not GameState.equip(_unit(), slot, id):
		return
	# What came off takes the pocket of what went on, if that pocket is now empty
	if pocket >= 0 and GameState.item_count(id) <= 0:
		_pockets[pocket] = ""
		if old != "" and not _pockets.has(old):
			_pockets[pocket] = old
	_refresh()

# --- The figure ------------------------------------------------------------

func _process(delta: float) -> void:
	_time += delta
	var f := int(_time / 0.65) % 2
	if f != _figure_frame and _figure:
		_figure_frame = f
		_figure.texture = _plate(_sprite(), _figure_look, f)

func _sprite() -> String:
	return GameState.unit_template(_unit()).get("sprite", "knight")

func _show_figure(gear: Dictionary) -> void:
	_figure_look = GameState.gear_look(gear)
	if _figure:
		_figure.texture = _plate(_sprite(), _figure_look, max(_figure_frame, 0))

## The figure standing on a small dark painted ground, ready to be shown at PLATE_SCALE
static func _plate(kind: String, look: Dictionary, frame: int) -> Texture2D:
	var key := "%s|%s|%d" % [kind, JSON.stringify(look), frame]
	if _plates.has(key):
		return _plates[key]
	var img := Image.create(PLATE.x, PLATE.y, false, Image.FORMAT_RGBA8)
	var top := Color("#2b3231")
	var low := Color("#3c4441")
	const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
	var ground := PLATE.y - 6
	for y in PLATE.y:
		for x in PLATE.x:
			var c: Color
			if y < ground:
				# Overcast sky, lighter toward the horizon, with a few ordered-dither steps
				var t := float(y) / ground
				var step: float = floor(t * 4.0 + BAYER[(y % 4) * 4 + x % 4] / 16.0) / 4.0
				c = top.lerp(low, step)
			else:
				var g := float(y - ground) / 6.0
				c = Color("#30362c").lerp(Color("#1f231e"), floor(g * 3.0 + BAYER[(y % 4) * 4 + x % 4] / 16.0) / 3.0)
			img.set_pixel(x, y, c)
	# A shadow under the feet
	var feet := Vector2(PLATE.x / 2.0, ground + 2)
	for y in range(ground, PLATE.y):
		for x in PLATE.x:
			var d := Vector2((x + 0.5 - feet.x) / 9.0, (y + 0.5 - feet.y) / 2.2)
			if d.length() < 1.0:
				img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.35))
	var fig := CharacterArt.dressed_frame(kind, look, CharacterArt.ROW_DOWN, frame)
	var fs := fig.get_size()
	var at := Vector2i(int(feet.x - fs.x / 2.0), int(feet.y) + 1 - (fs.y - CharacterArt.FEET_GAP))
	img.blend_rect(fig, Rect2i(Vector2i.ZERO, fs), at)
	var tex := ImageTexture.create_from_image(img)
	_plates[key] = tex
	return tex
