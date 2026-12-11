extends VBoxContainer

## Compendium page of the in-game menu: what Aldric has learned so far, from
## data/compendium.json. Entries appear as the story reaches them, and grow as more
## is learned; anything not yet read is marked with a dot. Q / E change section.

signal read

var _categories: Array = []
var _cat: int = 0
var _tabs: HBoxContainer
var _list: VBoxContainer
var _title: Label
var _portrait: TextureRect
var _portrait_frame: PanelContainer
var _body: Label
var _count: Label

func _ready() -> void:
	add_theme_constant_override("separation", 12)
	var head := HBoxContainer.new()
	add_child(head)
	head.add_child(MenuStyle.heading("Compendium"))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_tabs = HBoxContainer.new()
	head.add_child(_tabs)
	add_child(MenuStyle.rule())

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(row)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 260
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

	# The open entry, like a page in a book
	var page := MenuStyle.panel(22, Color(0.11, 0.085, 0.065, 0.95))
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(page)
	var text_col := VBoxContainer.new()
	text_col.add_theme_constant_override("separation", 12)
	page.add_child(text_col)
	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 16)
	text_col.add_child(title_row)
	_portrait_frame = MenuStyle.panel(3)
	title_row.add_child(_portrait_frame)
	_portrait = TextureRect.new()
	_portrait.custom_minimum_size = Vector2(96, 96)
	_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_frame.add_child(_portrait)
	_title = MenuStyle.label("", 30, MenuStyle.GOLD, true)
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(_title)
	text_col.add_child(MenuStyle.rule())
	var body_scroll := ScrollContainer.new()
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	text_col.add_child(body_scroll)
	_body = MenuStyle.wrapped("", 19)
	_body.add_theme_font_override("font", Fonts.serif())
	_body.add_theme_font_size_override("font_size", 21)
	_body.add_theme_constant_override("line_spacing", 4)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.add_child(_body)

	_count = MenuStyle.label("", 14, MenuStyle.MUTED)
	add_child(_count)

	_categories = GameState.load_json(GameState.COMPENDIUM_PATH).get("categories", [])
	for i in _categories.size():
		var b := MenuStyle.button(_categories[i], 18)
		b.pressed.connect(func():
			_show_category(i)
			focus_first())
		_tabs.add_child(b)
	_show_category(0)

func focus_first() -> void:
	if _list.get_child_count() > 0:
		_list.get_child(0).grab_focus()
	elif _tabs.get_child_count() > 0:
		_tabs.get_child(_cat).grab_focus()

func cycle(dir: int) -> void:
	if not _categories.is_empty():
		_show_category(posmod(_cat + dir, _categories.size()))
		focus_first()

func _show_category(i: int) -> void:
	_cat = i
	for t in _tabs.get_child_count():
		var b: Button = _tabs.get_child(t)
		MenuStyle.set_current(b, t == i)
	MenuStyle.clear(_list)
	var all := GameState.compendium_entries()
	var entries := all.filter(func(e): return e.get("category", "") == _categories[i])
	for t in _tabs.get_child_count():
		var unread := all.any(func(e): return e.get("category", "") == _categories[t] and GameState.compendium_is_new(e))
		_tabs.get_child(t).text = _categories[t] + (" •" if unread else "")
	for e in entries:
		var b := MenuStyle.button("", 19)
		_set_label(b, e)
		_list.add_child(b)
		b.focus_entered.connect(func(): _open(e, b))
	_count.text = "%d entries learned     Q / E: change section" % all.size()
	if entries.is_empty():
		_title.text = ""
		_portrait_frame.visible = false
		_body.text = "Nothing yet."
	else:
		_open(entries[0], null)

func _set_label(b: Button, e: Dictionary) -> void:
	b.text = ("• " if GameState.compendium_is_new(e) else "   ") + e.title

func _open(e: Dictionary, b: Button) -> void:
	_title.text = e.title
	_body.text = e.body
	_portrait_frame.visible = e.has("portrait")
	if e.has("portrait"):
		_portrait.texture = PortraitArt.get_portrait(e.portrait)
	# Only count it read once it's been chosen in the list
	if b != null and GameState.compendium_is_new(e):
		GameState.compendium_mark_seen(e)
		_set_label(b, e)
		read.emit()
