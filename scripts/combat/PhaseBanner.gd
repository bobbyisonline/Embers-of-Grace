extends Control
class_name PhaseBanner

## The "YOUR TURN" / "ENEMY TURN" sweep at the start of each phase: a dark band opens
## across the middle of the screen, the words slide in from the right, hold, and slide
## out to the left. While it plays it swallows clicks, so nothing happens underneath.
## `await banner.play(...)` returns once it's gone.

const BAND_HEIGHT := 132.0
const SLIDE_IN := 0.32
const HOLD := 0.65
const SLIDE_OUT := 0.26

var _band: ColorRect
var _edges: Array[ColorRect] = []
var _text: Control
var _title: Label
var _sub: Label

static func create() -> PhaseBanner:
	var b := PhaseBanner.new()
	b.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	b._build()
	b.hide()
	return b

func _build() -> void:
	_band = ColorRect.new()
	_band.color = Color(0.03, 0.025, 0.03, 0.82)
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_band)
	for i in 2:
		var edge := ColorRect.new()
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(edge)
		_edges.append(edge)

	_text = Control.new()
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_text)
	var spaced := FontVariation.new()
	spaced.base_font = Fonts.serif()
	spaced.spacing_glyph = 10
	_title = Label.new()
	_title.add_theme_font_override("font", spaced)
	_title.add_theme_font_size_override("font_size", 66)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_title.add_theme_constant_override("outline_size", 12)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.add_child(_title)
	_sub = Label.new()
	_sub.add_theme_font_override("font", Fonts.serif_italic())
	_sub.add_theme_font_size_override("font_size", 22)
	_sub.add_theme_color_override("font_color", Color(0.95, 0.88, 0.72))
	_sub.add_theme_color_override("font_outline_color", Color.BLACK)
	_sub.add_theme_constant_override("outline_size", 6)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.add_child(_sub)

func play(title: String, subtitle: String, color: Color) -> void:
	var view := get_viewport_rect().size
	var mid := view.y / 2.0
	_title.text = title
	_title.add_theme_color_override("font_color", color)
	_sub.text = subtitle
	for e in _edges:
		e.color = color
		e.size = Vector2(view.x, 3)
	_title.size = Vector2(view.x, 80)
	_title.position = Vector2(0, -52)
	_sub.size = Vector2(view.x, 30)
	_sub.position = Vector2(0, 26)
	_text.position = Vector2(view.x, mid)
	_text.modulate.a = 1.0

	# The band opens from a line to its full height
	_band.size = Vector2(view.x, 0)
	_band.position = Vector2(0, mid)
	_band.modulate.a = 1.0
	_set_edges(mid, 0.0)
	show()

	var open := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	open.tween_property(_band, "size:y", BAND_HEIGHT, 0.18)
	open.tween_property(_band, "position:y", mid - BAND_HEIGHT / 2.0, 0.18)
	open.tween_method(func(h): _set_edges(mid, h), 0.0, BAND_HEIGHT, 0.18)
	open.tween_property(_text, "position:x", 0.0, SLIDE_IN).set_trans(Tween.TRANS_BACK).set_delay(0.06)
	await open.finished
	await get_tree().create_timer(HOLD).timeout

	var close := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	close.tween_property(_text, "position:x", -view.x, SLIDE_OUT)
	close.tween_property(_band, "size:y", 0.0, 0.2).set_delay(SLIDE_OUT * 0.6)
	close.tween_property(_band, "position:y", mid, 0.2).set_delay(SLIDE_OUT * 0.6)
	close.tween_method(func(h): _set_edges(mid, h), BAND_HEIGHT, 0.0, 0.2).set_delay(SLIDE_OUT * 0.6)
	await close.finished
	hide()

## The thin colored rules along the band's top and bottom edge
func _set_edges(mid: float, height: float) -> void:
	_edges[0].position = Vector2(0, mid - height / 2.0 - 3)
	_edges[1].position = Vector2(0, mid + height / 2.0)
	for e in _edges:
		e.visible = height > 1.0
