class_name PortraitArt
extends RefCounted

## Placeholder pixel-art dialogue portraits (48x48 head-and-shoulders busts).
## Real illustrated portraits override these: put a PNG at
## res://assets/portraits/<id>.png and the dialogue box uses it instead.

const SIZE := 48
const PORTRAIT_DIR := "res://assets/portraits/"

static var _cache: Dictionary = {}

## Returns an illustrated portrait if one exists, otherwise the generated placeholder
static func get_portrait(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var path := PORTRAIT_DIR + id + ".png"
	var tex: Texture2D
	if ResourceLoader.exists(path):
		tex = load(path)
	else:
		tex = ImageTexture.create_from_image(_draw(id))
	_cache[id] = tex
	return tex

# --- Drawing helpers -------------------------------------------------------

static func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for x in range(int(cx - rx) - 1, int(cx + rx) + 2):
		for y in range(int(cy - ry) - 1, int(cy + ry) + 2):
			if x < 0 or y < 0 or x >= SIZE or y >= SIZE:
				continue
			var dx := (x + 0.5 - cx) / rx
			var dy := (y + 0.5 - cy) / ry
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, c)

static func _rect(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h).intersection(Rect2i(0, 0, SIZE, SIZE)), c)

static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < SIZE and y < SIZE:
		img.set_pixel(x, y, c)

static func _background(img: Image, top: Color, bottom: Color) -> void:
	for y in range(SIZE):
		_rect(img, 0, y, SIZE, 1, top.lerp(bottom, y / float(SIZE - 1)))

## Shoulders, neck and a shaded face. Returns nothing; features are drawn after.
static func _bust(img: Image, skin: Color, cloth: Color, head_y: float = 20.0, head_scale: float = 1.0) -> void:
	_ellipse(img, 24, 50, 21, 13, cloth)                      # shoulders
	_rect(img, 20, int(head_y + 8 * head_scale), 8, 8, skin.darkened(0.18))  # neck
	_ellipse(img, 24, head_y, 9.0 * head_scale, 11.0 * head_scale, skin)      # face
	# Shade the far side of the face
	for y in range(SIZE):
		for x in range(27, SIZE):
			var c := img.get_pixel(x, y)
			if c.is_equal_approx(skin):
				var t: float = clamp((x - 27) / 6.0, 0.0, 1.0)
				img.set_pixel(x, y, skin.darkened(0.08 + 0.14 * t))

static func _eyes(img: Image, y: int, iris: Color, spacing: int = 4, white: bool = true) -> void:
	for side in [-1, 1]:
		var x: int = 24 + side * spacing - (1 if side < 0 else 0)
		if white:
			_rect(img, x - 1, y, 3, 2, Color(0.92, 0.9, 0.86))
		_rect(img, x, y, 1, 2, iris)
		_px(img, x, y, iris.darkened(0.5))

static func _brows(img: Image, y: int, c: Color, spacing: int = 4, angry: bool = false) -> void:
	for side in [-1, 1]:
		var x: int = 24 + side * spacing - 2
		_rect(img, x, y, 4, 1, c)
		if angry:
			_px(img, 24 + side * (spacing - 2) - (1 if side < 0 else 0), y + 1, c)

static func _mouth(img: Image, y: int, w: int, c: Color) -> void:
	_rect(img, 24 - w / 2, y, w, 1, c)

static func _nose(img: Image, y: int, skin: Color) -> void:
	_rect(img, 24, y, 1, 3, skin.darkened(0.2))
	_px(img, 23, y + 3, skin.darkened(0.25))

# --- Characters ------------------------------------------------------------

static func _draw(id: String) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	match id:
		"aldric": _aldric(img)
		"elara": _elara(img)
		"wat": _wat(img)
		"maud": _maud(img)
		"gravedigger": _gravedigger(img)
		"brigand_hungry": _brigand(img, Color(0.25, 0.17, 0.1), Color(0.55, 0.25, 0.16), true)
		"brigand_thin": _brigand(img, Color(0.4, 0.32, 0.2), Color(0.38, 0.36, 0.22), false)
		"sick_man": _sick_man(img)
		"osric": _osric(img)
		_: _unknown(img)
	return img

static func _aldric(img: Image) -> void:
	_background(img, Color(0.13, 0.15, 0.22), Color(0.07, 0.07, 0.1))
	var skin := Color(0.82, 0.64, 0.52)
	var mail := Color(0.48, 0.49, 0.52)
	_ellipse(img, 24, 19, 12, 14, mail)                       # mail coif behind the face
	for y in range(6, 34, 2):                                 # mail rings
		for x in range(12, 37, 2):
			if img.get_pixel(x, y).is_equal_approx(mail):
				img.set_pixel(x + (y / 2) % 2, y, mail.darkened(0.25))
	_bust(img, skin, Color(0.24, 0.32, 0.5))
	_rect(img, 10, 40, 28, 2, mail)                           # mail at the collar
	_rect(img, 22, 38, 4, 10, Color(0.34, 0.44, 0.66))        # surcoat stripe
	_brows(img, 16, Color(0.25, 0.17, 0.1), 4, true)
	_eyes(img, 18, Color(0.3, 0.35, 0.4))
	_nose(img, 19, skin)
	for p in [[19, 25], [21, 27], [26, 26], [28, 25], [23, 28], [25, 28], [20, 24], [29, 24]]:
		_px(img, p[0], p[1], skin.darkened(0.35))             # stubble
	_mouth(img, 26, 5, Color(0.45, 0.25, 0.2))
	for i in range(5):                                        # old scar across the cheek
		_px(img, 17 + i, 20 + i, Color(0.7, 0.42, 0.38))

static func _elara(img: Image) -> void:
	_background(img, Color(0.42, 0.34, 0.18), Color(0.16, 0.11, 0.07))
	_ellipse(img, 24, 21, 15, 15, Color(1.0, 0.92, 0.6, 0.18)) # faint glow
	var hair := Color(0.55, 0.26, 0.12)
	var skin := Color(0.96, 0.84, 0.74)
	_ellipse(img, 24, 22, 12, 15, hair)                       # long hair behind
	_rect(img, 12, 22, 24, 18, hair)
	_bust(img, skin, Color(0.4, 0.45, 0.55), 22.0, 0.9)
	_ellipse(img, 24, 13, 9, 5, hair)                         # fringe
	_rect(img, 15, 14, 3, 14, hair)
	_rect(img, 30, 14, 3, 14, hair)
	_eyes(img, 21, Color(0.45, 0.7, 0.85), 4)                 # bright eyes
	_px(img, 20, 21, Color.WHITE)
	_px(img, 28, 21, Color.WHITE)
	_brows(img, 19, hair.darkened(0.2), 4)
	_px(img, 24, 24, skin.darkened(0.15))
	_mouth(img, 27, 3, Color(0.72, 0.4, 0.4))

static func _wat(img: Image) -> void:
	_background(img, Color(0.25, 0.3, 0.2), Color(0.1, 0.12, 0.08))
	var skin := Color(0.92, 0.75, 0.62)
	_bust(img, skin, Color(0.42, 0.48, 0.3), 24.0, 0.85)
	var straw := Color(0.82, 0.66, 0.32)
	_ellipse(img, 24, 15, 9, 5, straw)
	for x in range(15, 34, 3):
		_rect(img, x, 17, 2, 3, straw)
	_eyes(img, 23, Color(0.35, 0.28, 0.18), 4)
	_brows(img, 21, straw.darkened(0.3), 4)
	for p in [[19, 26], [21, 27], [27, 26], [29, 27], [20, 28]]:
		_px(img, p[0], p[1], Color(0.75, 0.45, 0.3))          # freckles
	_mouth(img, 29, 4, Color(0.6, 0.35, 0.3))

static func _maud(img: Image) -> void:
	_background(img, Color(0.3, 0.2, 0.22), Color(0.12, 0.08, 0.09))
	var skin := Color(0.84, 0.68, 0.58)
	var scarf := Color(0.82, 0.79, 0.7)
	_ellipse(img, 24, 20, 12, 14, scarf)                      # headscarf
	_rect(img, 12, 20, 24, 16, scarf)
	_bust(img, skin, Color(0.45, 0.26, 0.3), 21.0, 0.95)
	_ellipse(img, 24, 11, 10, 4, scarf)
	_brows(img, 17, Color(0.4, 0.3, 0.25), 4)
	_eyes(img, 19, Color(0.3, 0.25, 0.2), 4)
	_rect(img, 19, 22, 3, 1, skin.darkened(0.2))              # tired lines
	_rect(img, 27, 22, 3, 1, skin.darkened(0.25))
	_nose(img, 20, skin)
	_mouth(img, 27, 5, Color(0.5, 0.3, 0.28))
	_px(img, 21, 28, skin.darkened(0.2))
	_px(img, 27, 28, skin.darkened(0.25))

static func _gravedigger(img: Image) -> void:
	_background(img, Color(0.2, 0.2, 0.2), Color(0.07, 0.07, 0.07))
	var skin := Color(0.74, 0.62, 0.54)
	var hood := Color(0.36, 0.3, 0.22)
	_ellipse(img, 24, 19, 13, 15, hood)
	_bust(img, skin, hood.darkened(0.1), 21.0)
	_ellipse(img, 24, 10, 11, 5, hood)
	_rect(img, 13, 10, 4, 20, hood)
	_rect(img, 31, 10, 4, 20, hood)
	_brows(img, 17, Color(0.55, 0.55, 0.55), 4)
	_eyes(img, 19, Color(0.15, 0.12, 0.1), 4, false)          # deep-set, no whites
	_nose(img, 20, skin)
	for y in range(25, 32):
		for x in range(17, 32):
			if (x + y) % 2 == 0 and img.get_pixel(x, y).r > 0.6:
				img.set_pixel(x, y, Color(0.6, 0.6, 0.6))     # grey stubble
	_mouth(img, 27, 4, Color(0.35, 0.25, 0.22))

static func _brigand(img: Image, hair: Color, cloth: Color, bearded: bool) -> void:
	_background(img, Color(0.28, 0.16, 0.12), Color(0.1, 0.06, 0.05))
	var skin := Color(0.78, 0.58, 0.46)
	_bust(img, skin, cloth, 21.0, 0.95 if bearded else 0.85)
	_ellipse(img, 24, 12, 10, 5, hair)
	if bearded:
		_ellipse(img, 24, 28, 8, 6, hair)                     # beard
		_rect(img, 21, 26, 7, 1, Color(0.4, 0.2, 0.18))       # mouth in the beard
	else:
		_rect(img, 18, 23, 2, 4, skin.darkened(0.2))           # hollow cheeks
		_rect(img, 29, 23, 2, 4, skin.darkened(0.3))
		_mouth(img, 27, 4, Color(0.45, 0.28, 0.25))
	_brows(img, 17, hair, 4, true)
	_eyes(img, 19, Color(0.25, 0.2, 0.15), 4)
	_nose(img, 20, skin)
	_rect(img, 14, 21, 2, 1, Color(0.3, 0.25, 0.2))           # dirt
	_rect(img, 31, 24, 1, 2, Color(0.3, 0.25, 0.2))

static func _sick_man(img: Image) -> void:
	_background(img, Color(0.25, 0.24, 0.2), Color(0.1, 0.1, 0.08))
	var skin := Color(0.82, 0.76, 0.62)
	_bust(img, skin, Color(0.62, 0.6, 0.55), 21.0)
	_ellipse(img, 24, 12, 9, 4, Color(0.3, 0.22, 0.15))
	_eyes(img, 19, Color(0.3, 0.3, 0.3), 4)
	_rect(img, 18, 21, 4, 1, Color(0.5, 0.4, 0.4))            # dark rings
	_rect(img, 27, 21, 4, 1, Color(0.5, 0.4, 0.4))
	_mouth(img, 27, 3, Color(0.5, 0.35, 0.35))
	_ellipse(img, 16, 32, 2, 2, Color(0.2, 0.12, 0.14))        # swelling at the neck

static func _osric(img: Image) -> void:
	_background(img, Color(0.25, 0.02, 0.04), Color(0.03, 0.01, 0.02))
	var skin := Color(0.86, 0.84, 0.8)
	_bust(img, skin, Color(0.08, 0.07, 0.09), 20.0)
	_rect(img, 19, 37, 10, 3, Color(0.92, 0.92, 0.92))        # collar
	_ellipse(img, 15.5, 16, 2.5, 4, Color(0.15, 0.12, 0.12))   # tonsure ring of hair
	_ellipse(img, 32.5, 16, 2.5, 4, Color(0.15, 0.12, 0.12))
	_rect(img, 18, 19, 4, 3, Color(0.15, 0.1, 0.12))          # sunken sockets
	_rect(img, 26, 19, 4, 3, Color(0.15, 0.1, 0.12))
	_px(img, 20, 20, Color(1.0, 0.15, 0.1))                   # red eyes
	_px(img, 28, 20, Color(1.0, 0.15, 0.1))
	_nose(img, 21, skin)
	_rect(img, 20, 27, 9, 1, Color(0.2, 0.1, 0.12))           # too-wide smile
	_px(img, 19, 26, Color(0.2, 0.1, 0.12))
	_px(img, 29, 26, Color(0.2, 0.1, 0.12))

static func _unknown(img: Image) -> void:
	_background(img, Color(0.2, 0.2, 0.22), Color(0.08, 0.08, 0.1))
	_bust(img, Color(0.15, 0.15, 0.17), Color(0.12, 0.12, 0.14), 21.0)
