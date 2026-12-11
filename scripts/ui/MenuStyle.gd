class_name MenuStyle
extends RefCounted

## Shared look for the menus: a book. Pages are stained vellum (PaperArt) written in brown-black
## ink, headings are rubricated in red like a manuscript's, and the choice under your hand is
## marked by the scribe's pointing hand. The menu's page list sits on a leather spine with
## dull gilt lettering. Everything is set in the book serif; no rounded boxes, no glows.

const INK := Color("#2a2018")
const FADED := Color("#6a5b46")
const RUBRIC := Color("#8c2a1a")
const RULE := Color("#5a4733")
const GILT := Color("#c2ad78")
const GILT_DIM := Color("#8d7b55")
const GILT_LIT := Color("#ecdcaa")

# Older names, still used by the pages
const TEXT := INK
const MUTED := FADED
const GOLD := RUBRIC
const GOOD := Color("#2f5a27")
const BAD := Color("#8c2a1a")

static var _theme: Theme

## Theme for anything built inside a menu: serif ink text, ink sliders and scrollbars
static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = Fonts.serif()
	t.default_font_size = 19
	t.set_color("font_color", "Label", INK)

	var line := StyleBoxFlat.new()
	line.bg_color = Color(RULE, 0.55)
	line.content_margin_top = 2
	line.content_margin_bottom = 2
	t.set_stylebox("slider", "HSlider", line)
	var filled := line.duplicate() as StyleBoxFlat
	filled.bg_color = RUBRIC
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	t.set_icon("grabber", "HSlider", PaperArt.lozenge(INK))
	t.set_icon("grabber_highlight", "HSlider", PaperArt.lozenge(RUBRIC))
	var focus_line := StyleBoxFlat.new()
	focus_line.bg_color = Color(0, 0, 0, 0)
	focus_line.border_color = Color(RUBRIC, 0.6)
	focus_line.border_width_bottom = 2
	t.set_stylebox("focus", "HSlider", focus_line)

	var track := StyleBoxFlat.new()
	track.bg_color = Color(RULE, 0.15)
	track.content_margin_left = 3
	track.content_margin_right = 3
	t.set_stylebox("scroll", "VScrollBar", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var g := StyleBoxFlat.new()
		g.bg_color = Color(RULE, 0.55 if state == "grabber" else 0.85)
		t.set_stylebox(state, "VScrollBar", g)
	_theme = t
	return t

## A vellum page
static func panel(margin: int = 28, _unused = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", PaperArt.vellum(margin))
	p.theme = theme()
	return p

## The leather spine
static func spine(margin: int = 26) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", PaperArt.leather(margin))
	p.theme = theme()
	return p

## A box ruled in ink on the page, no fill: for portraits and descriptions
static func inset(margin: int = 12) -> PanelContainer:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.35, 0.25, 0.12, 0.06)
	s.border_color = Color(RULE, 0.7)
	s.set_border_width_all(1)
	s.set_content_margin_all(margin)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", s)
	return p

static func label(text: String, font_size: int = 18, color: Color = INK, _serif: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Fonts.serif())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l

static var _heading_font: FontVariation

## A rubricated heading: red, in spaced capitals
static func heading(text: String, font_size: int = 26) -> Label:
	if _heading_font == null:
		_heading_font = FontVariation.new()
		_heading_font.base_font = Fonts.serif()
		_heading_font.spacing_glyph = 3
	var l := label(text.to_upper(), font_size, RUBRIC)
	l.add_theme_font_override("font", _heading_font)
	return l

static func wrapped(text: String, font_size: int = 18, color: Color = INK) -> Label:
	var l := label(text, font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

## A double rule in ink, as a scribe ruled under a heading
static func rule(width: float = 0.0, color: Color = RULE) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, 9)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL if width == 0.0 else Control.SIZE_SHRINK_CENTER
	c.draw.connect(func():
		c.draw_rect(Rect2(0, 2, c.size.x, 2), Color(color, 0.75))
		c.draw_rect(Rect2(0, 6, c.size.x, 1), Color(color, 0.45)))
	return c

static func _plain_box() -> StyleBoxEmpty:
	var s := StyleBoxEmpty.new()
	s.content_margin_left = 4
	s.content_margin_right = 10
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	return s

## A choice on the page: ink text; under your hand it turns red and the pointing hand appears.
## hover_focus: hovering moves the keyboard focus too, so only one thing is marked. Off for buttons
## whose focus does something (the menu's page list switches page on focus).
static func button(text: String, font_size: int = 22, _serif: bool = true, hover_focus: bool = true) -> Button:
	return _make_button(text, font_size, hover_focus, INK, RUBRIC, RUBRIC, Color(INK, 0.3))

## A choice on the leather spine, in dull gilt
static func spine_button(text: String, font_size: int = 22) -> Button:
	var b := _make_button(text, font_size, false, GILT, GILT_LIT, GILT_LIT, Color(GILT, 0.3))
	b.set_meta("spine", true)
	return b

static func _make_button(text: String, font_size: int, hover_focus: bool, normal: Color, hover: Color, hand: Color, disabled: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", Fonts.serif())
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", normal)
	b.add_theme_color_override("font_hover_color", hover)
	b.add_theme_color_override("font_focus_color", hover)
	b.add_theme_color_override("font_pressed_color", hover)
	b.add_theme_color_override("font_hover_pressed_color", hover)
	b.add_theme_color_override("font_disabled_color", disabled)
	b.add_theme_constant_override("h_separation", 8)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(state, _plain_box() if state != "focus" else StyleBoxEmpty.new())
	# The hand shows on the focused choice; an empty icon of the same size keeps the text still
	var blank := PaperArt.manicule(hand, true)
	var hand_tex := PaperArt.manicule(hand)
	b.icon = blank
	b.add_theme_color_override("icon_normal_color", Color.WHITE)
	b.add_theme_color_override("icon_focus_color", Color.WHITE)
	b.add_theme_color_override("icon_hover_color", Color.WHITE)
	b.add_theme_color_override("icon_pressed_color", Color.WHITE)
	b.focus_entered.connect(func(): b.icon = hand_tex)
	b.focus_exited.connect(func(): b.icon = blank)
	if hover_focus:
		b.mouse_entered.connect(func():
			if not b.disabled:
				b.grab_focus())
	return b

## Mark a button as the open page or tab: it stays red (gilt on the spine) and underlined
static func set_current(b: Button, on: bool) -> void:
	var spine_b: bool = b.get_meta("spine", false)
	var s := _plain_box()
	if on:
		var u := StyleBoxFlat.new()
		u.bg_color = Color(0, 0, 0, 0)
		u.border_color = Color(GILT if spine_b else RUBRIC, 0.7)
		u.border_width_bottom = 2
		u.content_margin_left = 4
		u.content_margin_right = 10
		u.content_margin_top = 3
		u.content_margin_bottom = 3
		b.add_theme_stylebox_override("normal", u)
		b.add_theme_stylebox_override("hover", u)
	else:
		b.add_theme_stylebox_override("normal", s)
		b.add_theme_stylebox_override("hover", _plain_box())
	var base: Color = (GILT_LIT if on else GILT) if spine_b else (RUBRIC if on else INK)
	b.add_theme_color_override("font_color", base)

## Stat text with a + or - change, colored
static func delta_text(d: int) -> String:
	return ("+%d" % d) if d > 0 else str(d)

static func delta_color(d: int) -> Color:
	return GOOD if d > 0 else (BAD if d < 0 else FADED)

## A pocket of the satchel (Party and Items pages): a leather recess holding one item's
## picture, a quality strip along its foot for gear, a count in the corner. A gilt edge
## shows under the hand, a brighter one on the chosen pocket. Fill it with set_pocket.
static func pocket_button(size: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(size, size)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	b.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var box := PaperArt.pocket()
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(state, box)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.draw.connect(_draw_pocket.bind(b))
	set_pocket(b, "")
	return b

## Put an item in a pocket ("" empties it). fade dims the picture, not the pocket, so a
## faded pocket still reads as full.
static func set_pocket(b: Button, id: String, count: int = 1, fade: float = 1.0) -> void:
	b.set_meta("item", id)
	b.set_meta("count", count)
	b.set_meta("fade", fade)
	b.icon = ItemIcons.icon(id) if id != "" else null
	for c in ["icon_normal_color", "icon_hover_color", "icon_focus_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_disabled_color"]:
		b.add_theme_color_override(c, Color(1, 1, 1, fade))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if id != "" else Control.CURSOR_ARROW
	b.queue_redraw()

static func _draw_pocket(b: Button) -> void:
	var id: String = b.get_meta("item", "")
	if id == "":
		return
	if GameState.slot_of(id) != "":
		var q: Color = GameState.item_quality(id)[1]
		q.a = b.get_meta("fade", 1.0)
		b.draw_rect(Rect2(3, b.size.y - 6, b.size.x - 6, 3), q)
	var count: int = b.get_meta("count", 1)
	if count > 1:
		# On a small dark tab in the corner, so it reads over the picture
		b.draw_rect(Rect2(b.size.x - 22, 2, 20, 15), Color("#1d120a", 0.85))
		b.draw_string(Fonts.serif(), Vector2(b.size.x - 22, 14), "x%d" % count, HORIZONTAL_ALIGNMENT_CENTER, 20, 13, GILT_LIT)
	if b.has_focus():
		b.draw_rect(Rect2(1.5, 1.5, b.size.x - 3, b.size.y - 3), GILT_LIT, false, 3.0)
	elif b.is_hovered():
		b.draw_rect(Rect2(1, 1, b.size.x - 2, b.size.y - 2), GILT, false, 2.0)

## Remove all children of a container
static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
