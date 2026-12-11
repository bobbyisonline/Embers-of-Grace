extends CanvasLayer

## The in-game menu. Autoloaded as "GameMenu".
## Tab or M opens it while exploring or on your turn in battle; Esc also opens it while exploring.
## The game pauses while it's open. Pages: Party (equipment), Items, Compendium, Save, Load,
## Settings, and back to the title. Also shows small notices ("Game saved", new compendium entries).

const PartyPage := preload("res://scripts/ui/PartyPage.gd")
const ItemsPage := preload("res://scripts/ui/ItemsPage.gd")
const CompendiumPage := preload("res://scripts/ui/CompendiumPage.gd")
const SavePage := preload("res://scripts/ui/SavePage.gd")

var _root: Control
var _sidebar: VBoxContainer
var _content: PanelContainer
var _status: Label
var _buttons: Dictionary = {}   # page id -> Button
var _page: Control
var _page_id: String = ""
var _confirm_title: bool = false

const GILT_RAMP := ["#eedda6", "#dcc68c", "#c6ad72", "#ad935c", "#937a49", "#7c663c", "#6a5633"]

var _toasts: VBoxContainer
var _known_entries = null   # compendium ids already unlocked, to notice new ones

func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.visible = false
	_build_toasts()
	GameState.flag_set.connect(_on_flag_set)
	EventBus.game_loaded.connect(reset_known)

func is_open() -> bool:
	return _root.visible

# --- Opening and closing ---------------------------------------------------

## Can the menu open over the current scene?
func _can_open() -> bool:
	if not GameState.in_game or GameState.is_transitioning or Dialogue.is_active or get_tree().paused:
		return false
	var scene := get_tree().current_scene
	if scene == null:
		return false
	if scene.has_method("save_position"):   # exploring
		return not scene.busy and scene.player and scene.player.can_move()
	if scene.scene_file_path == GameState.BATTLE_SCENE:
		var cs = scene.get_node_or_null("CombatState")
		return cs != null and not cs.battle_over and cs.current_phase == Constants.TurnPhase.PLAYER \
			and cs.current_state != Constants.ActionState.ANIMATING
	return false

func open(page: String = "party") -> void:
	if is_open():
		return
	_root.visible = true
	get_tree().paused = true
	# Notices from before the menu opened would sit on top of it
	for t in _toasts.get_children():
		t.queue_free()
	_refresh_status()
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.15)
	_show_page(page)
	_buttons[page].grab_focus()

func close() -> void:
	if not is_open():
		return
	_root.visible = false
	_confirm_title = false
	_buttons.title.text = "Return to Title"
	if _page_id == "settings":
		SettingsPanel.commit()
	_set_page(null, "")
	get_viewport().gui_release_focus()
	get_tree().paused = false

func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		if event.is_action_pressed("menu") and _can_open():
			get_viewport().set_input_as_handled()
			open()
		elif event.is_action_pressed("cancel") and event is InputEventKey and event.physical_keycode == KEY_ESCAPE \
				and _can_open() and get_tree().current_scene.has_method("save_position"):
			get_viewport().set_input_as_handled()
			open()
		return

	if event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("cancel"):
		get_viewport().set_input_as_handled()
		_back()
	elif _page and (event.is_action_pressed("ui_page_left") or event.is_action_pressed("ui_page_right")):
		if _page.has_method("cycle"):
			get_viewport().set_input_as_handled()
			_page.cycle(-1 if event.is_action_pressed("ui_page_left") else 1)

## Esc: step back out of the page, then out of the menu
func _back() -> void:
	var focus := get_viewport().gui_get_focus_owner()
	var in_page := _page != null and focus != null and _page.is_ancestor_of(focus)
	if in_page:
		if _page.has_method("back") and _page.back():
			return
		_buttons[_page_id].grab_focus()
	else:
		close()

# --- Building --------------------------------------------------------------

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.theme = MenuStyle.theme()
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.01, 0.01, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_root.add_child(_vignette())

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	_root.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	margin.add_child(row)

	# Left: the menu
	var side := MenuStyle.spine(26)
	side.custom_minimum_size.x = 290
	row.add_child(side)
	_sidebar = VBoxContainer.new()
	_sidebar.add_theme_constant_override("separation", 4)
	side.add_child(_sidebar)

	# The book's name, stamped on the spine in the same letters as the title screen
	var img := TitleArt.title_image(GILT_RAMP, Color("#120a06"), Color(0, 0, 0, 0))
	var title := TextureRect.new()
	title.texture = ImageTexture.create_from_image(img)
	title.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title.custom_minimum_size = Vector2(img.get_width() * 2, img.get_height() * 2)
	title.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_sidebar.add_child(title)
	_status = MenuStyle.label("", 15, MenuStyle.GILT_DIM)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sidebar.add_child(_status)
	_sidebar.add_child(MenuStyle.rule(0, MenuStyle.GILT_DIM))

	for item in [["resume", "Resume"], ["party", "Party"], ["items", "Items"], ["compendium", "Compendium"],
			["save", "Save Game"], ["load", "Load Game"], ["settings", "Settings"], ["title", "Return to Title"]]:
		var id: String = item[0]
		# Hovering a page's name only lights it: the page changes on a click or the keyboard,
		# so passing over the list on the way to the page doesn't swap it out
		var b := MenuStyle.spine_button(item[1], 22)
		_sidebar.add_child(b)
		_buttons[id] = b
		b.pressed.connect(_on_sidebar_pressed.bind(id))
		if id not in ["resume", "title"]:
			b.focus_entered.connect(_show_page.bind(id))
		if id == "settings":
			_sidebar.add_child(MenuStyle.rule(0, MenuStyle.GILT_DIM))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sidebar.add_child(spacer)
	var keys := MenuStyle.wrapped("Arrows / mouse: choose\nEnter: select    Esc: back\nTab / M: close", 14, MenuStyle.GILT_DIM)
	keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sidebar.add_child(keys)

	# Right: the open page
	_content = MenuStyle.panel(40)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_content)

func _vignette() -> TextureRect:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.55)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.1, 1.1)
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _refresh_status() -> void:
	var where := ""
	var scene := get_tree().current_scene
	if scene and scene.has_method("save_position"):
		where = scene.data.get("name", "")
	elif scene and "config" in scene:
		where = scene.config.get("title", "Battle")
	_status.text = "%s\n%s\n%s" % [GameState.chapter_name(), where, GameState.format_time(GameState.play_seconds)]
	var unread := GameState.compendium_entries().any(func(e): return GameState.compendium_is_new(e))
	_buttons.compendium.text = "Compendium  •" if unread else "Compendium"

# --- Pages -----------------------------------------------------------------

func _on_sidebar_pressed(id: String) -> void:
	match id:
		"resume":
			close()
		"title":
			if _confirm_title:
				close()
				GameState.return_to_title()
			else:
				_confirm_title = true
				_buttons.title.text = "Unsaved progress is lost. Sure?"
		_:
			_show_page(id)
			if _page and _page.has_method("focus_first"):
				_page.focus_first()

func _show_page(id: String) -> void:
	if _confirm_title:
		_confirm_title = false
		_buttons.title.text = "Return to Title"
	if id == _page_id and _page:
		return
	if _page_id == "settings":
		SettingsPanel.commit()
	var page: Control
	match id:
		"party":
			page = PartyPage.new()
		"items":
			page = ItemsPage.new()
		"compendium":
			page = CompendiumPage.new()
			page.read.connect(func(): _refresh_status())
		"save":
			page = SavePage.new()
			page.saving = true
			page.saved.connect(_refresh_status)
		"load":
			page = SavePage.new()
			page.saving = false
			page.loading_started.connect(close)
		"settings":
			page = _settings_page()
	_set_page(page, id)

func _set_page(page: Control, id: String) -> void:
	if _page:
		_content.remove_child(_page)
		_page.queue_free()
	_page = page
	_page_id = id
	for key in _buttons:
		if key not in ["resume", "title"]:
			MenuStyle.set_current(_buttons[key], key == id)
	if page:
		_content.add_child(page)

func _settings_page() -> Control:
	var page := _SettingsPage.new()
	page.add_theme_constant_override("separation", 14)
	page.add_child(MenuStyle.heading("Settings"))
	page.add_child(MenuStyle.rule())
	page.settings = SettingsPanel.new()
	page.add_child(page.settings)
	return page

class _SettingsPage extends VBoxContainer:
	var settings: SettingsPanel
	func focus_first() -> void:
		settings.first_control.grab_focus()

# --- Notices ---------------------------------------------------------------

func _build_toasts() -> void:
	_toasts = VBoxContainer.new()
	_toasts.add_theme_constant_override("separation", 8)
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_toasts.offset_left = -400
	_toasts.offset_right = -24
	_toasts.offset_top = 24
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)

## A small notice in the top-right corner that fades away
func toast(title: String, detail: String) -> void:
	var p := MenuStyle.panel(30)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	p.add_child(box)
	box.add_child(MenuStyle.label(title, 17, MenuStyle.GOLD, true))
	if detail != "":
		box.add_child(MenuStyle.label(detail, 15, MenuStyle.MUTED))
	_toasts.add_child(p)
	p.modulate.a = 0.0
	var t := p.create_tween()
	t.tween_property(p, "modulate:a", 1.0, 0.3)
	t.tween_interval(3.2)
	t.tween_property(p, "modulate:a", 0.0, 0.8)
	t.tween_callback(p.queue_free)

## Forget which compendium entries are known (new game or load); worked out once the flags are in
func reset_known() -> void:
	_known_entries = null
	_recount_known.call_deferred()

func _recount_known() -> void:
	_known_entries = {}
	for e in GameState.compendium_entries():
		_known_entries[e.id] = true

func _on_flag_set(_flag: String) -> void:
	if not GameState.in_game or _known_entries == null or is_open():
		return
	for e in GameState.compendium_entries():
		if not _known_entries.has(e.id):
			_known_entries[e.id] = true
			toast("New in the Compendium", e.title)
