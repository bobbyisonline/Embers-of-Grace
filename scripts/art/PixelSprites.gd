class_name PixelSprites
extends RefCounted

## Placeholder pixel-art characters, drawn in code until real sprites exist.
## Every sprite is 48x48 with the figure's feet at about y = 40.
## Used both on the battle grid (full size) and in exploration (half size).

const SIZE := 48
const CX := 24
const CY := 24

static var _cache: Dictionary = {}

static func get_texture(kind: String) -> Texture2D:
	if _cache.has(kind):
		return _cache[kind]
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	match kind:
		"knight": _knight(img)
		"cleric": _cleric(img)
		"brigand": _brigand(img, Color(0.62, 0.28, 0.18), 11)
		"brigand2": _brigand(img, Color(0.42, 0.38, 0.22), 23)
		"risen": _risen(img)
		"priest": _priest(img)
		"woman": _villager(img, Color(0.42, 0.28, 0.32), Color(0.75, 0.7, 0.6), true)
		"gravedigger": _villager(img, Color(0.33, 0.31, 0.26), Color(0.55, 0.55, 0.55), false)
		"boy": _child(img)
		"sick_man": _sick_man(img)
		"horse": _horse(img)
		"crow": _crow(img)
		"bubble": _bubble(img)
		_: _villager(img, Color(0.4, 0.4, 0.4), Color(0.3, 0.2, 0.1), false)
	if kind != "bubble":
		_add_outline(img)
	var tex := ImageTexture.create_from_image(img)
	_cache[kind] = tex
	return tex

## Fill a rectangle given as offsets from the sprite center
static func _r(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	img.fill_rect(Rect2i(CX + x, CY + y, w, h), c)

static func _p(img: Image, x: int, y: int, c: Color) -> void:
	img.set_pixel(CX + x, CY + y, c)

static func _disc(img: Image, x: int, y: int, r2: int, c: Color) -> void:
	for dx in range(-4, 5):
		for dy in range(-4, 5):
			if dx * dx + dy * dy < r2:
				_p(img, x + dx, y + dy, c)

# --- Characters ------------------------------------------------------------

static func _knight(img: Image) -> void:
	var armor := Color(0.32, 0.42, 0.62)
	var metal := Color(0.62, 0.62, 0.68)
	var leather := Color(0.4, 0.27, 0.15)
	_r(img, -5, -14, 11, 9, metal)                 # helmet
	_r(img, -3, -11, 7, 1, Color(0.12, 0.12, 0.16)) # visor slit
	_r(img, -2, -5, 5, 3, metal.darkened(0.25))     # neck
	_r(img, -7, -2, 15, 12, armor)                 # surcoat
	_r(img, -1, -2, 3, 12, armor.lightened(0.25))   # stripe
	_r(img, -7, 5, 15, 1, leather)                 # belt
	_r(img, -9, -3, 3, 5, metal)                   # shoulders
	_r(img, 7, -3, 3, 5, metal)
	_r(img, -9, 2, 2, 6, metal.darkened(0.2))      # arms
	_r(img, 8, 2, 2, 6, metal.darkened(0.2))
	_r(img, -4, 10, 3, 6, metal.darkened(0.3))     # legs
	_r(img, 2, 10, 3, 6, metal.darkened(0.3))
	_r(img, 11, -8, 1, 16, Color(0.82, 0.82, 0.88)) # sword
	_r(img, 9, 7, 5, 1, leather)

static func _cleric(img: Image) -> void:
	var robe := Color(0.86, 0.78, 0.5)
	var skin := Color(1.0, 0.86, 0.72)
	var hair := Color(0.55, 0.36, 0.18)
	_disc(img, 0, -6, 12, skin)                    # head (smaller: she is a child)
	_r(img, -4, -11, 9, 3, hair)                   # hair
	_r(img, -4, -9, 2, 8, hair)
	_r(img, 3, -9, 2, 8, hair)
	for y in range(-1, 15):                         # robe, wider at the hem
		var w := 4 + int(y / 4)
		_r(img, -w, y, w * 2 + 1, 1, robe)
	_r(img, -5, 4, 11, 1, robe.darkened(0.25))     # sash
	_r(img, 9, -8, 1, 22, Color(0.5, 0.33, 0.18))  # staff
	_r(img, 8, -10, 3, 3, Color(1.0, 0.95, 0.55))  # staff glow

static func _brigand(img: Image, cloth: Color, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var skin := Color(0.78, 0.58, 0.46)
	var hair := Color(0.25, 0.17, 0.1)
	for x in range(-4, 5):
		for y in range(-4, 4):
			if abs(x) + abs(y) < 7:
				_p(img, x, y - 8, skin)
	_r(img, -4, -12, 9, 2, hair)
	_r(img, -3, -5, 7, 2, hair)                    # beard
	for x in range(-6, 7):
		for y in range(-2, 9):
			if rng.randf() > 0.1:
				_p(img, x, y, cloth)
	_r(img, -7, -1, 1, 8, cloth.darkened(0.3))
	_r(img, 7, -1, 1, 8, cloth.darkened(0.3))
	_r(img, -4, 9, 3, 7, cloth.darkened(0.4))
	_r(img, 2, 9, 3, 7, cloth.darkened(0.4))
	_r(img, 9, -6, 1, 14, Color(0.45, 0.32, 0.2))  # weapon haft
	_r(img, 8, -8, 4, 4, Color(0.6, 0.6, 0.62))    # weapon head

static func _risen(img: Image) -> void:
	var skin := Color(0.55, 0.62, 0.5)
	var shroud := Color(0.72, 0.7, 0.62)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_disc(img, 1, -7, 14, skin)                    # head, tilted forward
	_p(img, -1, -8, Color(0.1, 0.05, 0.05))         # empty eyes
	_p(img, 3, -8, Color(0.1, 0.05, 0.05))
	_r(img, 0, -4, 3, 1, Color(0.25, 0.2, 0.2))    # mouth
	for x in range(-6, 7):                          # torn shroud
		for y in range(-2, 13):
			if rng.randf() > 0.15 or y < 4:
				_p(img, x, y, shroud.darkened(rng.randf() * 0.2))
	_r(img, 6, 0, 6, 2, skin)                      # arms reaching forward
	_r(img, 6, 4, 6, 2, skin)
	_r(img, -3, 13, 2, 3, skin.darkened(0.3))      # bare feet
	_r(img, 2, 13, 2, 3, skin.darkened(0.3))

static func _priest(img: Image) -> void:
	var cassock := Color(0.12, 0.1, 0.12)
	var skin := Color(0.85, 0.82, 0.78)
	_disc(img, 0, -10, 14, skin)
	_p(img, -2, -11, Color(0.9, 0.1, 0.1))          # red eyes
	_p(img, 2, -11, Color(0.9, 0.1, 0.1))
	_r(img, -3, -6, 7, 2, Color(0.9, 0.9, 0.9))    # collar
	for y in range(-4, 16):
		var w := 6 + int(y / 5)
		_r(img, -w, y, w * 2 + 1, 1, cassock)
	_r(img, -1, 0, 3, 8, Color(0.55, 0.45, 0.2))   # tarnished cross
	_r(img, -3, 2, 7, 2, Color(0.55, 0.45, 0.2))
	_r(img, -10, -2, 3, 9, cassock)                # spread arms
	_r(img, 8, -2, 3, 9, cassock)

static func _villager(img: Image, cloth: Color, hair: Color, is_woman: bool) -> void:
	var skin := Color(0.86, 0.68, 0.55)
	_disc(img, 0, -8, 14, skin)
	if is_woman:
		_r(img, -5, -13, 11, 4, Color(0.8, 0.78, 0.7))  # headscarf
		_r(img, -5, -10, 2, 6, Color(0.8, 0.78, 0.7))
		_r(img, 4, -10, 2, 6, Color(0.8, 0.78, 0.7))
		for y in range(-3, 16):
			var w := 5 + int(y / 5)
			_r(img, -w, y, w * 2 + 1, 1, cloth)
	else:
		_r(img, -4, -13, 9, 3, hair)
		_r(img, -6, -3, 13, 12, cloth)
		_r(img, -7, -2, 1, 8, cloth.darkened(0.3))
		_r(img, 7, -2, 1, 8, cloth.darkened(0.3))
		_r(img, -4, 9, 3, 7, cloth.darkened(0.4))
		_r(img, 2, 9, 3, 7, cloth.darkened(0.4))
		_r(img, 9, -10, 1, 22, Color(0.45, 0.32, 0.2)) # spade handle
		_r(img, 8, 10, 3, 5, Color(0.55, 0.55, 0.58))  # spade blade

static func _child(img: Image) -> void:
	var skin := Color(0.9, 0.72, 0.6)
	var tunic := Color(0.45, 0.5, 0.35)
	_disc(img, 0, 0, 12, skin)
	_r(img, -4, -4, 9, 2, Color(0.75, 0.6, 0.3))   # straw hair
	_r(img, -5, 4, 11, 8, tunic)
	_r(img, -3, 12, 2, 4, skin.darkened(0.2))
	_r(img, 2, 12, 2, 4, skin.darkened(0.2))
	_r(img, 6, 6, 5, 4, Color(0.75, 0.58, 0.32))   # loaf of bread

static func _sick_man(img: Image) -> void:
	# Lying down, drawn sideways on a pallet
	var skin := Color(0.82, 0.7, 0.6)
	_r(img, -16, 8, 32, 6, Color(0.6, 0.5, 0.3))   # straw pallet
	_disc(img, -11, 6, 10, skin)
	_r(img, -7, 4, 20, 5, Color(0.7, 0.68, 0.62))  # blanket
	_p(img, -9, 8, Color(0.15, 0.1, 0.12))          # plague swelling
	_p(img, -8, 8, Color(0.15, 0.1, 0.12))

static func _horse(img: Image) -> void:
	var coat := Color(0.42, 0.28, 0.17)
	var mane := Color(0.15, 0.1, 0.07)
	_r(img, -14, -2, 24, 11, coat)                 # body
	_r(img, 7, -14, 6, 14, coat)                   # neck
	_r(img, 9, -18, 10, 6, coat)                   # head
	_r(img, 7, -16, 3, 12, mane)                   # mane
	_p(img, 15, -16, Color.BLACK)                   # eye
	_r(img, -16, -1, 3, 10, mane)                  # tail
	for x in [-12, -8, 3, 7]:
		_r(img, x, 9, 3, 7, coat.darkened(0.2))     # legs
	_r(img, -6, -3, 9, 4, Color(0.35, 0.2, 0.12))  # saddle

static func _crow(img: Image) -> void:
	var black := Color(0.08, 0.08, 0.1)
	_r(img, -4, 8, 8, 5, black)
	_r(img, 2, 5, 4, 4, black)
	_p(img, 6, 6, Color(0.4, 0.35, 0.2))            # beak
	_r(img, -6, 9, 2, 2, black)                    # tail
	_r(img, -1, 13, 1, 3, Color(0.3, 0.3, 0.3))
	_r(img, 2, 13, 1, 3, Color(0.3, 0.3, 0.3))

static func _bubble(img: Image) -> void:
	# A small "!" bubble shown over things you can examine
	_r(img, -4, -6, 9, 11, Color(0.08, 0.06, 0.05))
	_r(img, -3, -5, 7, 9, Color(0.98, 0.94, 0.82))
	_r(img, 0, -4, 1, 5, Color(0.7, 0.2, 0.1))
	_r(img, 0, 2, 1, 1, Color(0.7, 0.2, 0.1))
	_r(img, -1, 5, 3, 2, Color(0.08, 0.06, 0.05))

## Add a black outline around every opaque pixel
static func _add_outline(img: Image) -> void:
	var original := img.duplicate()
	for x in range(1, SIZE - 1):
		for y in range(1, SIZE - 1):
			if original.get_pixel(x, y).a > 0:
				continue
			for dx in [-1, 0, 1]:
				var done := false
				for dy in [-1, 0, 1]:
					if original.get_pixel(x + dx, y + dy).a > 0:
						img.set_pixel(x, y, Color.BLACK)
						done = true
						break
				if done:
					break
