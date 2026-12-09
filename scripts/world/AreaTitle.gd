extends Control
class_name AreaTitle

## The place name that rises in the middle of the screen the first time you
## arrive somewhere, then fades away. The player can keep walking meanwhile.

signal finished

const FADE_IN := 1.1
const HOLD := 2.2
const FADE_OUT := 1.6

var title: String = ""

func _ready() -> void:
	# A Control under a CanvasLayer has no parent rect, so size it to the screen
	position = Vector2.ZERO
	size = get_viewport().get_visible_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0

	# A soft dark band behind the words, fading out to both sides
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.62), Color(0, 0, 0, 0.62), Color(0, 0, 0, 0)])
	var band_tex := GradientTexture2D.new()
	band_tex.gradient = gradient
	band_tex.width = 256
	band_tex.height = 8

	var band := TextureRect.new()
	band.texture = band_tex
	band.anchor_left = 0.0
	band.anchor_right = 1.0
	band.anchor_top = 0.42
	band.anchor_bottom = 0.42
	band.offset_top = -62
	band.offset_bottom = 62
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(band)

	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.anchor_left = 0.0
	label.anchor_right = 1.0
	label.anchor_top = 0.42
	label.anchor_bottom = 0.42
	label.offset_top = -50
	label.offset_bottom = 34
	label.add_theme_font_override("font", Fonts.serif())
	label.add_theme_font_size_override("font_size", 62)
	label.add_theme_color_override("font_color", Color(0.93, 0.89, 0.8))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 3)
	label.add_theme_constant_override("shadow_outline_size", 10)
	add_child(label)

	# A thin rule under the name, brightest at the middle
	var rule_grad := Gradient.new()
	rule_grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	rule_grad.colors = PackedColorArray([Color(0.85, 0.66, 0.36, 0), Color(0.85, 0.66, 0.36, 0.9), Color(0.85, 0.66, 0.36, 0)])
	var rule_tex := GradientTexture2D.new()
	rule_tex.gradient = rule_grad
	rule_tex.width = 256
	rule_tex.height = 2
	var rule := TextureRect.new()
	rule.texture = rule_tex
	rule.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rule.anchor_left = 0.5
	rule.anchor_right = 0.5
	rule.anchor_top = 0.42
	rule.anchor_bottom = 0.42
	rule.offset_left = -260
	rule.offset_right = 260
	rule.offset_top = 40
	rule.offset_bottom = 42
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rule)

	# Drift up a little as it appears
	position.y = 10
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "modulate:a", 1.0, FADE_IN).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "position:y", 0.0, FADE_IN * 1.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tween.chain().tween_interval(HOLD)
	tween.chain().tween_property(self, "modulate:a", 0.0, FADE_OUT).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(_done)

func _done() -> void:
	finished.emit()
	queue_free()
