class_name ItemIcons
extends RefCounted

## Small pictures of items for the menus, drawn in code at 16x16 and shown at 3x.
## Weapons are drawn from their look's "weapon" (sword, axe, spear...), everything else from
## its "icon" (see data/items.json). Colors come from the item's look where it has one, so a
## rusted falchion and a fine arming sword are the same shape in different steel.
##
## Each picture is a few flat shapes; a pass then lights their top edges, shades their bottom
## edges and draws a dark outline round the lot.

const SIZE := 16
const OUTLINE := Color("#1c1612")
const GOLD := Color("#c9a659")
const IRON := Color("#55555c")

static var _cache: Dictionary = {}

## The picture for an item id
static func icon(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var def := GameState.item_def(id)
	var look: Dictionary = def.get("look", {})
	var shape: String = look.get("weapon", "") if def.get("kind", "") == "weapon" else def.get("icon", "")
	var tex := ImageTexture.create_from_image(_draw(shape, look))
	_cache[id] = tex
	return tex

## A faint ink drawing of what belongs in an empty slot
static func ghost(slot: String, ink: Color) -> Texture2D:
	var key := "ghost|%s|%s" % [slot, ink.to_html()]
	if _cache.has(key):
		return _cache[key]
	var shape: String = {"weapon": "sword", "armor": "gambeson", "charm": "beads"}.get(slot, "sword")
	var img := _draw(shape, {})
	for y in SIZE:
		for x in SIZE:
			if img.get_pixel(x, y).a > 0.0:
				img.set_pixel(x, y, Color(ink, 0.28))
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex

static func _col(look: Dictionary, key: String, fallback: Color) -> Color:
	var v = look.get(key, null)
	return Color(v) if v is String else fallback

static func _draw(shape: String, look: Dictionary) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var steel := _col(look, "steel", Color("#c3c9d6"))
	var wood := _col(look, "wood", Color("#7a5434"))
	var hilt := _col(look, "hilt", Color("#5a3a22"))
	var cloth := _col(look, "over", _col(look, "top", Color("#b3a07a")))
	match shape:
		"sword":
			_ln(img, 6, 9, 13, 2, steel.lightened(0.2))
			_ln(img, 7, 9, 13, 3, steel.darkened(0.15))
			_ln(img, 3, 8, 7, 12, GOLD)
			_ln(img, 4, 11, 2, 13, hilt)
			_p(img, 1, 14, GOLD)
		"greatsword":
			_ln(img, 5, 9, 13, 1, steel.lightened(0.2))
			_ln(img, 5, 10, 14, 1, steel)
			_ln(img, 6, 10, 14, 2, steel.darkened(0.2))
			_ln(img, 2, 8, 7, 13, IRON)
			_ln(img, 4, 11, 2, 13, hilt)
			_ln(img, 3, 11, 2, 12, hilt)
			_p(img, 1, 14, IRON)
		"axe":
			_ln(img, 3, 14, 10, 3, wood)
			_ln(img, 4, 14, 11, 3, wood.darkened(0.2))
			_disc(img, 12.0, 5.5, 3.2, steel)
			_ln(img, 14, 3, 14, 8, steel.lightened(0.3))
		"spear":
			_ln(img, 2, 14, 10, 6, wood)
			_ln(img, 3, 14, 11, 6, wood.darkened(0.2))
			_ln(img, 10, 5, 14, 1, steel.lightened(0.2))
			_ln(img, 11, 6, 14, 2, steel)
			_ln(img, 10, 6, 13, 2, steel)
			_ln(img, 8, 6, 10, 8, IRON)
		"crossbow":
			_ln(img, 2, 13, 10, 5, wood)
			_ln(img, 3, 13, 11, 5, wood.darkened(0.2))
			_ln(img, 6, 2, 14, 10, steel.darkened(0.1))
			_ln(img, 6, 3, 13, 10, steel.darkened(0.3))
			_ln(img, 6, 2, 9, 8, Color("#d8cfb8"))
			_ln(img, 14, 10, 9, 8, Color("#d8cfb8"))
			_p(img, 5, 11, IRON)
		"mace":
			_ln(img, 2, 14, 9, 7, IRON)
			_ln(img, 3, 14, 10, 7, IRON.darkened(0.3))
			_disc(img, 11.0, 5.0, 3.2, steel)
			for f in [Vector2i(11, 1), Vector2i(14, 5), Vector2i(8, 4), Vector2i(13, 2), Vector2i(9, 7)]:
				_p(img, f.x, f.y, steel.darkened(0.4))
		"staff":
			_ln(img, 3, 15, 11, 4, wood)
			_ln(img, 4, 15, 12, 4, wood.darkened(0.2))
			var orb := _col(look, "orb", Color("#ffe9a0"))
			_disc(img, 12.5, 2.5, 2.2, orb)
			_p(img, 12, 2, Color.WHITE)
		"gambeson", "brigandine", "mail", "plates":
			var body := cloth
			if shape == "mail":
				body = _col(look, "top", Color("#8f95a2"))
			_tunic(img, body, Color(body).darkened(0.1) if shape != "plates" else Color("#9aa0aa"))
			match shape:
				"gambeson":
					for y in [6, 8, 10, 12]:
						_ln(img, 5, y, 10, y, body.darkened(0.25))
				"brigandine":
					for y in [6, 9, 12]:
						for x in [5, 7, 9]:
							_p(img, x, y, Color("#b8bcc4"))
				"mail":
					for y in range(4, 14):
						for x in range(1, 15):
							if img.get_pixel(x, y).a > 0.0 and (x + y) % 2 == 0:
								img.set_pixel(x, y, body.darkened(0.25))
				"plates":
					for y in [5, 8, 11]:
						for x in [5, 10]:
							_p(img, x, y, GOLD)
					_ln(img, 7, 4, 7, 13, GOLD.darkened(0.2))
		"cloak", "habit":
			for y in range(6, 15):
				var half := 2 + (y - 6) * 0.55
				_ln(img, int(8 - half), y, int(8 + half), y, cloth)
			_disc(img, 8.0, 4.5, 3.2, cloth)
			_disc(img, 8.0, 5.0, 1.6, cloth.darkened(0.6))
			if shape == "habit":
				_ln(img, 4, 10, 12, 10, _col(look, "belt", Color("#8a7a58")))
				_p(img, 9, 11, _col(look, "belt", Color("#8a7a58")))
				_p(img, 9, 12, _col(look, "belt", Color("#8a7a58")))
		"mantle":
			for y in range(5, 12):
				var half := 3 + (y - 5) * 0.75
				_ln(img, int(8 - half), y, int(8 + half), y, cloth)
			_ln(img, 5, 4, 10, 4, _col(look, "collar", Color("#6a5a3e")))
			_ln(img, 5, 5, 10, 5, _col(look, "collar", Color("#6a5a3e")))
			_disc(img, 8.0, 7.5, 1.2, Color("#efe6d2"))
		"beads":
			for i in 10:
				var a := TAU * i / 10.0 - PI / 2
				_p(img, int(round(8 + cos(a) * 5.0)), int(round(6 + sin(a) * 4.5)), Color("#6a4630"))
			_ln(img, 8, 11, 8, 15, Color("#5a3a22"))
			_ln(img, 6, 12, 10, 12, Color("#5a3a22"))
		"ampulla":
			_ln(img, 5, 2, 8, 5, Color("#7a6a50"))
			_ln(img, 11, 2, 8, 5, Color("#7a6a50"))
			_ln(img, 7, 5, 9, 5, Color("#8d8f94"))
			_ln(img, 7, 6, 9, 6, Color("#8d8f94"))
			_disc(img, 8.0, 10.0, 3.8, Color("#8d8f94"))
			_ln(img, 8, 8, 8, 12, Color("#5e6066"))
			_ln(img, 6, 10, 10, 10, Color("#5e6066"))
		"dice":
			_rect(img, 2, 7, 7, 12, Color("#e6dcc2"))
			_rect(img, 8, 3, 13, 8, Color("#d8ccb0"))
			for d in [Vector2i(3, 8), Vector2i(6, 11), Vector2i(4, 9), Vector2i(5, 10), Vector2i(9, 4), Vector2i(12, 7), Vector2i(12, 4), Vector2i(9, 7)]:
				_p(img, d.x, d.y, OUTLINE)
		"pomander":
			_ln(img, 8, 1, 8, 3, Color("#7a6a50"))
			_disc(img, 8.0, 9.0, 5.0, Color("#b08a3e"))
			for h in [Vector2i(6, 7), Vector2i(10, 7), Vector2i(8, 9), Vector2i(6, 11), Vector2i(10, 11), Vector2i(8, 13), Vector2i(8, 5)]:
				_p(img, h.x, h.y, Color("#4a3418"))
		"ring":
			_disc(img, 8.0, 10.0, 4.6, GOLD)
			_disc(img, 8.0, 10.0, 3.0, Color(0, 0, 0, 0), true)
			_disc(img, 8.0, 4.5, 2.6, GOLD.darkened(0.1))
			_p(img, 8, 4, GOLD.darkened(0.5))
			_p(img, 7, 5, GOLD.darkened(0.5))
		"poultice":
			_disc(img, 8.0, 9.0, 5.0, Color("#d8ccaa"))
			_ln(img, 3, 9, 13, 9, Color("#6a8a3e"))
			_ln(img, 8, 4, 8, 14, Color("#6a8a3e"))
			_disc(img, 8.0, 4.0, 1.5, Color("#d8ccaa"))
		"bird":
			_disc(img, 8.0, 9.0, 4.0, Color("#d8c49a"))
			_disc(img, 11.5, 5.5, 2.4, Color("#d8c49a"))
			_ln(img, 2, 7, 5, 9, Color("#c8b48a"))
			_ln(img, 2, 8, 4, 10, Color("#c8b48a"))
			_p(img, 14, 5, Color("#8a6a3a"))
			_p(img, 12, 5, OUTLINE)
			_ln(img, 6, 9, 10, 9, Color("#b09a70"))
		_:
			_disc(img, 8.0, 8.0, 4.0, Color("#8a7a5a"))
	_shade(img)
	_outline(img)
	return img

## A tunic laid flat: body, short sleeves and a neck
static func _tunic(img: Image, body: Color, sleeves: Color) -> void:
	_rect(img, 4, 3, 11, 13, body)
	_rect(img, 1, 3, 3, 8, sleeves)
	_rect(img, 12, 3, 14, 8, sleeves)
	_rect(img, 6, 2, 9, 2, body)
	_rect(img, 7, 3, 8, 4, body.darkened(0.55))

# --- Drawing ---------------------------------------------------------------

static func _p(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < SIZE and y < SIZE:
		img.set_pixel(x, y, c)

static func _ln(img: Image, x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	var dx := absi(x1 - x0)
	var dy := -absi(y1 - y0)
	var sx := 1 if x0 < x1 else -1
	var sy := 1 if y0 < y1 else -1
	var err := dx + dy
	while true:
		_p(img, x0, y0, c)
		if x0 == x1 and y0 == y1:
			return
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy

static func _rect(img: Image, x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			_p(img, x, y, c)

## A filled circle; with clear, it cuts a hole instead
static func _disc(img: Image, cx: float, cy: float, r: float, c: Color, clear: bool = false) -> void:
	for y in SIZE:
		for x in SIZE:
			if Vector2(x + 0.5 - cx, y + 0.5 - cy).length() <= r:
				img.set_pixel(x, y, Color(0, 0, 0, 0) if clear else c)

## Light from above: top edges lighter, bottom edges darker
static func _shade(img: Image) -> void:
	var src: Image = img.duplicate()
	for y in SIZE:
		for x in SIZE:
			var c := src.get_pixel(x, y)
			if c.a == 0.0:
				continue
			var above := y == 0 or src.get_pixel(x, y - 1).a == 0.0
			var below := y == SIZE - 1 or src.get_pixel(x, y + 1).a == 0.0
			if above:
				img.set_pixel(x, y, c.lightened(0.22))
			elif below:
				img.set_pixel(x, y, c.darkened(0.25))

static func _outline(img: Image) -> void:
	var src: Image = img.duplicate()
	for y in SIZE:
		for x in SIZE:
			if src.get_pixel(x, y).a > 0.0:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < SIZE and ny < SIZE and src.get_pixel(nx, ny).a > 0.0:
					img.set_pixel(x, y, OUTLINE)
					break
