class_name MenuStyle
extends RefCounted

## Shared look for the title screen and the in-game menu: dark panels edged in old
## gold, serif headings, and buttons that light up like a coal when chosen.

const GOLD := Color(0.95, 0.78, 0.45)
const GOLD_DIM := Color(0.72, 0.55, 0.28)
const EMBER := Color(0.98, 0.58, 0.25)
const INK := Color(0.07, 0.055, 0.05, 0.97)
const TEXT := Color(0.93, 0.89, 0.82)
const MUTED := Color(0.93, 0.89, 0.82, 0.55)
const GOOD := Color(0.55, 0.9, 0.55)
const BAD := Color(0.95, 0.45, 0.4)

static func panel_style(bg: Color = INK, border: Color = GOLD_DIM, margin: int = 24) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(margin)
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.shadow_size = 10
	return s

static func panel(margin: int = 24, bg: Color = INK) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(bg, GOLD_DIM, margin))
	return p

static func label(text: String, font_size: int = 18, color: Color = TEXT, serif: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if serif:
		l.add_theme_font_override("font", Fonts.serif())
	return l

static func heading(text: String, font_size: int = 30) -> Label:
	var l := label(text, font_size, GOLD, true)
	l.add_theme_color_override("font_shadow_color", Color(0.4, 0.1, 0.02, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l

static func wrapped(text: String, font_size: int = 18, color: Color = TEXT) -> Label:
	var l := label(text, font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

## A thin gold rule with a diamond in the middle
static func rule(width: float = 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(width, 12)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL if width == 0.0 else Control.SIZE_SHRINK_CENTER
	c.draw.connect(func():
		var w := c.size.x
		var y := c.size.y / 2.0
		c.draw_line(Vector2(0, y), Vector2(w / 2.0 - 8, y), Color(GOLD_DIM, 0.7), 1.0)
		c.draw_line(Vector2(w / 2.0 + 8, y), Vector2(w, y), Color(GOLD_DIM, 0.7), 1.0)
		var d := PackedVector2Array([Vector2(w / 2.0, y - 4), Vector2(w / 2.0 + 4, y), Vector2(w / 2.0, y + 4), Vector2(w / 2.0 - 4, y)])
		c.draw_colored_polygon(d, GOLD))
	return c

## A menu button: plain text that warms to ember-gold with a glowing bar when hovered or chosen
static func button(text: String, font_size: int = 22, serif: bool = true) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", font_size)
	if serif:
		b.add_theme_font_override("font", Fonts.serif())
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.add_theme_color_override("font_focus_color", GOLD)
	b.add_theme_color_override("font_pressed_color", EMBER)
	b.add_theme_color_override("font_hover_pressed_color", EMBER)
	b.add_theme_color_override("font_disabled_color", Color(TEXT, 0.3))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.content_margin_left = 18
	normal.content_margin_right = 14
	normal.content_margin_top = 6
	normal.content_margin_bottom = 6
	var lit := normal.duplicate() as StyleBoxFlat
	lit.bg_color = Color(0.55, 0.25, 0.08, 0.28)
	lit.border_color = EMBER
	lit.border_width_left = 3
	lit.set_corner_radius_all(3)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_stylebox_override("hover", lit)
	b.add_theme_stylebox_override("focus", lit)
	b.add_theme_stylebox_override("pressed", lit)
	b.add_theme_stylebox_override("hover_pressed", lit)
	# Hovering with the mouse moves the keyboard focus too, so only one thing is lit
	b.mouse_entered.connect(func():
		if not b.disabled:
			b.grab_focus())
	return b

## Mark a button as the current page (a steady glow that stays when focus moves on)
static func set_current(b: Button, on: bool) -> void:
	var s := StyleBoxFlat.new()
	s.content_margin_left = 18
	s.content_margin_right = 14
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	if on:
		s.bg_color = Color(0.45, 0.2, 0.06, 0.22)
		s.border_color = GOLD_DIM
		s.border_width_left = 3
	else:
		s.bg_color = Color(0, 0, 0, 0)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_color_override("font_color", GOLD if on else TEXT)

## Stat text with a + or - change, colored
static func delta_text(d: int) -> String:
	return ("+%d" % d) if d > 0 else str(d)

static func delta_color(d: int) -> Color:
	return GOOD if d > 0 else (BAD if d < 0 else MUTED)

## Remove all children of a container
static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()
