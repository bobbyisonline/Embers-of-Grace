class_name Fonts
extends RefCounted

## Shared fonts. Uses a serif font installed on the system (Georgia, Garamond...),
## falling back to Godot's default if none is found.

static var _serif: SystemFont
static var _serif_italic: SystemFont

static func serif() -> Font:
	if _serif == null:
		_serif = SystemFont.new()
		_serif.font_names = PackedStringArray(["Garamond", "Georgia", "Palatino Linotype", "Book Antiqua", "Times New Roman", "serif"])
		_serif.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	return _serif

static func serif_italic() -> Font:
	if _serif_italic == null:
		_serif_italic = SystemFont.new()
		_serif_italic.font_names = serif().font_names
		_serif_italic.font_italic = true
	return _serif_italic
