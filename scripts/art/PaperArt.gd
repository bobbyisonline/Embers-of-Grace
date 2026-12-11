class_name PaperArt
extends RefCounted

## Pixel textures for the menus, drawn in code: a stained vellum page ruled in ink, a
## tooled leather cover, and the pointing hand (manicule) scribes drew in the margin.
## Each is built from big square pixels (S screen pixels each), like the rest of the art,
## and used as a nine-patch, so a page of any size keeps its border and its stains.

const S := 3            # screen pixels per art pixel
const EDGE := 9         # border width, in art pixels
const CENTER := 64      # the repeating middle, in art pixels (seamless)
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

const VELLUM := ["#a2946f", "#ad9f7b", "#b7aa86", "#bfb38f", "#c6ba98"]
const LEATHER := ["#1e140e", "#241811", "#2b1d15", "#32221a", "#3a281e"]

static var _cache: Dictionary = {}

static func _threshold(x: int, y: int) -> float:
	return (BAYER[(y % 4) * 4 + (x % 4)] + 0.5) / 16.0

## Scale an art-pixel image up to screen pixels
static func _upscale(img: Image) -> Image:
	var out := img.duplicate()
	out.resize(img.get_width() * S, img.get_height() * S, Image.INTERPOLATE_NEAREST)
	return out

static func _box(img: Image, margin: int) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(_upscale(img))
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		box.set_texture_margin(side, EDGE * S)
		box.set_content_margin(side, margin)
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return box

## A sheet of mottled material: seamless blotches, dithered between the given tones,
## darker toward its outer edge
static func _sheet(tones: Array, seed_value: int, wear: float) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = 0.06
	n.fractal_octaves = 3
	var blotch := n.get_seamless_image(CENTER, CENTER, false, false, 0.2)
	var size := CENTER + EDGE * 2
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			# Sample the seamless map so the border strips tile in step with the middle
			var v := blotch.get_pixel(posmod(x - EDGE, CENTER), posmod(y - EDGE, CENTER)).r
			var edge_d: int = mini(mini(x, y), mini(size - 1 - x, size - 1 - y))
			v -= clampf((5 - edge_d) / 5.0, 0.0, 1.0) * wear
			var t := clampf(v, 0.0, 0.999) * (tones.size() - 1)
			var band := int(t)
			var c: String = tones[mini(band + 1, tones.size() - 1)] if (t - band) > _threshold(x, y) else tones[band]
			img.set_pixel(x, y, Color(c))
			if edge_d == 0:
				img.set_pixel(x, y, Color(tones[0]).darkened(0.5))
	return img

## Draw a rectangular rule `inset` art pixels in from the edge of a nine-patch sheet
static func _rule(img: Image, inset: int, c: Color, skip: int = 0) -> void:
	var size := img.get_width()
	for i in range(inset, size - inset):
		if skip > 0 and i % skip == 0:
			continue
		for p in [Vector2i(i, inset), Vector2i(i, size - 1 - inset), Vector2i(inset, i), Vector2i(size - 1 - inset, i)]:
			img.set_pixel(p.x, p.y, c)

## Aged vellum, ruled with a double frame in brown ink, a few darker stains
static func vellum(margin: int = 28) -> StyleBoxTexture:
	if not _cache.has("vellum"):
		var img := _sheet(VELLUM, 349, 0.55)
		_rule(img, 4, Color("#5a4733"))
		_rule(img, 6, Color("#7b6a4e"))
		# Foxing: small rust spots
		var rng := RandomNumberGenerator.new()
		rng.seed = 13
		for i in 9:
			var p := Vector2i(rng.randi_range(EDGE, EDGE + CENTER - 3), rng.randi_range(EDGE, EDGE + CENTER - 3))
			img.set_pixel(p.x, p.y, Color("#8f7652"))
			if rng.randf() < 0.5:
				img.set_pixel(p.x + 1, p.y, Color("#9b845f"))
		_cache.vellum = img
	return _box(_cache.vellum, margin)

## Dark leather with a blind-tooled double line and small gilt stamps at the corners
static func leather(margin: int = 26) -> StyleBoxTexture:
	if not _cache.has("leather"):
		var img := _sheet(LEATHER, 1349, 0.35)
		_rule(img, 4, Color("#140c08"))
		_rule(img, 5, Color("#46321f"))
		_rule(img, 7, Color("#140c08"), 3)
		var size := img.get_width()
		for c in [Vector2i(4, 4), Vector2i(size - 5, 4), Vector2i(4, size - 5), Vector2i(size - 5, size - 5)]:
			for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				img.set_pixel(c.x + d.x, c.y + d.y, Color("#8c7442"))
		_cache.leather = img
	return _box(_cache.leather, margin)

## A dithered pick between tones for a value in 0..1
static func _tone(tones: Array, v: float, x: int, y: int) -> Color:
	var t := clampf(v, 0.0, 0.999) * (tones.size() - 1)
	var band := int(t)
	return Color(tones[mini(band + 1, tones.size() - 1)] if (t - band) > _threshold(x, y) else tones[band])

## Inside a rectangle with corners rounded by r
static func _in_round(x: int, y: int, x0: int, y0: int, x1: int, y1: int, r: int) -> bool:
	if x < x0 or x > x1 or y < y0 or y > y1:
		return false
	var cx := clampi(x, x0 + r, x1 - r)
	var cy := clampi(y, y0 + r, y1 - r)
	return Vector2(x - cx, y - cy).length() <= r + 0.25

## Dark every filled pixel that touches an empty one
static func _outline_mask(img: Image, mask: Dictionary, c: Color) -> void:
	for p in mask:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if not mask.has(p + d):
				img.set_pixelv(p, c)
				break

const SATCHEL := ["#2e1b10", "#3d2415", "#4b2e1b", "#5a3822", "#6a432a"]
const SATCHEL_DARK := Color("#170d07")
const STITCH := Color("#a3845a")
const BRASS := ["#5c4520", "#a88a45", "#e0c27a"]

## A leather satchel, w x h art pixels: two strap ends at the top, a flap (`flap` deep at its
## middle) closed with a brass buckle.
static func satchel(w: int, h: int, flap: int) -> Texture2D:
	var key := "satchel_%d_%d_%d" % [w, h, flap]
	if _cache.has(key):
		return _cache[key]
	var n := FastNoiseLite.new()
	n.seed = 77
	n.frequency = 0.08
	n.fractal_octaves = 3
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var top := 6
	var cx := (w - 1) / 2.0
	var leather := func(x: int, y: int, shift: float) -> Color:
		var v := (n.get_noise_2d(x, y) + 1.0) * 0.5 * 0.7 + 0.25 + shift
		return _tone(SATCHEL, v, x, y)

	# Strap ends, running up off the top
	for s in [12, w - 18]:
		var mask := {}
		for y in range(0, top + 3):
			for x in range(s, s + 6):
				mask[Vector2i(x, y)] = true
				img.set_pixel(x, y, leather.call(x, y, 0.05))
			if y % 2 == 0 and y < top:
				img.set_pixel(s + 2, y, STITCH.darkened(0.2))
		_outline_mask(img, mask, SATCHEL_DARK)

	# The body: rounded, its sides and foot falling into shadow
	var body := {}
	for y in range(top, h):
		for x in range(1, w - 1):
			if _in_round(x, y, 1, top, w - 2, h - 1, 6):
				body[Vector2i(x, y)] = true
				var edge: float = mini(x - 1, w - 2 - x)
				var shade := clampf((7.0 - edge) / 7.0, 0.0, 1.0) * 0.3 + clampf((y - (h - 12.0)) / 12.0, 0.0, 1.0) * 0.25
				img.set_pixel(x, y, leather.call(x, y, -shade))
	_outline_mask(img, body, SATCHEL_DARK)
	for p in body:
		var inner := _in_round(p.x, p.y, 4, top + 3, w - 5, h - 4, 4)
		var deeper := _in_round(p.x, p.y, 5, top + 4, w - 6, h - 5, 3)
		if inner and not deeper and (p.x + p.y) % 3 != 0:
			img.set_pixelv(p, STITCH.darkened(0.15))

	# The flap: a shallow arc at its foot, darker leather, stitched along the edge
	var foot := func(x: int) -> int:
		return top + flap - 5 + int(round(5.0 * sin(PI * x / float(w - 1))))
	var flap_mask := {}
	for x in w:
		for y in range(top - 1, foot.call(x) + 1):
			if _in_round(x, y, 0, top - 1, w - 1, h, 3):
				flap_mask[Vector2i(x, y)] = true
				img.set_pixel(x, y, leather.call(x, y, -0.12 if y > top else 0.25))
	# Its shadow on the body
	for x in range(1, w - 1):
		for y in [foot.call(x) + 1, foot.call(x) + 2]:
			if body.has(Vector2i(x, y)):
				img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.4 if y == foot.call(x) + 1 else 0.2))
	_outline_mask(img, flap_mask, SATCHEL_DARK)
	for x in range(3, w - 3):
		if x % 3 != 0:
			img.set_pixel(x, foot.call(x) - 2, STITCH)
	for y in range(top + 2, foot.call(3) - 1):
		if y % 3 != 0:
			img.set_pixel(3, y, STITCH)
			img.set_pixel(w - 4, y, STITCH)
	# Rivets where the straps meet the flap
	for s in [12, w - 18]:
		for rx in [s + 1, s + 4]:
			img.set_pixel(rx, top + 1, Color(BRASS[2]))
			img.set_pixel(rx, top + 2, Color(BRASS[0]))

	# The buckle: a tongue of strap from under the flap, through a brass frame
	var bx := int(cx) - 3
	var by: int = foot.call(int(cx)) - 3
	var tongue := {}
	for y in range(by, by + 10):
		for x in range(bx, bx + 7):
			tongue[Vector2i(x, y)] = true
			img.set_pixel(x, y, leather.call(x, y, -0.05))
	_outline_mask(img, tongue, SATCHEL_DARK)
	for y in range(by + 1, by + 8, 2):
		img.set_pixel(bx + 3, y + 1, SATCHEL_DARK)   # holes in the strap
	var fy := by + 4
	for x in range(bx - 2, bx + 9):
		for y in range(fy, fy + 6):
			var ring := x == bx - 2 or x == bx + 8 or y == fy or y == fy + 5
			if ring:
				img.set_pixel(x, y, Color(BRASS[2] if (y == fy or x == bx - 2) else BRASS[1]))
	for x in range(bx - 3, bx + 10):
		for y in range(fy - 1, fy + 7):
			var on_ring := (x >= bx - 2 and x <= bx + 8 and y >= fy and y <= fy + 5) and (x == bx - 2 or x == bx + 8 or y == fy or y == fy + 5)
			var near := x >= bx - 3 and x <= bx + 9 and y >= fy - 1 and y <= fy + 6
			if near and not on_ring and (x == bx - 3 or x == bx + 9 or y == fy - 1 or y == fy + 6):
				img.set_pixel(x, y, SATCHEL_DARK)
	for y in range(fy, fy + 6):
		img.set_pixel(bx + 3, y, Color(BRASS[1]))   # the prong

	var out := _upscale(img)
	_cache[key] = ImageTexture.create_from_image(out)
	return _cache[key]

## The lowest art row of the satchel's flap and buckle, so the pockets can start under it
static func satchel_clear_row(flap: int) -> int:
	return 6 + flap + 8

## A pocket sewn into the satchel: a dark recess with a lighter lip at its mouth
static func pocket() -> StyleBoxTexture:
	if not _cache.has("pocket"):
		var s := 18
		var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
		# Lined with undyed canvas, so dark iron and wood still show against it
		var lining := ["#4f3e2b", "#6b5a40", "#7d6b4f", "#8a785b"]
		for y in s:
			for x in s:
				var v := 0.1 if y <= 2 else (0.4 if y <= 4 else 0.62 + 0.3 * float(y) / s)
				img.set_pixel(x, y, _tone(lining, v, x, y))
		for x in s:
			img.set_pixel(x, 0, Color(SATCHEL[4]))
			img.set_pixel(x, 1, Color(SATCHEL[3]))
			img.set_pixel(x, s - 1, Color(SATCHEL[2]))
		for y in s:
			img.set_pixel(0, y, Color(SATCHEL[2]))
			img.set_pixel(s - 1, y, Color(SATCHEL[1]))
		for y in range(3, s - 2):
			if y % 3 != 0:
				img.set_pixel(1, y, STITCH.darkened(0.35))
				img.set_pixel(s - 2, y, STITCH.darkened(0.35))
		_cache.pocket = img
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(_upscale(_cache.pocket))
	box.set_content_margin_all(3)
	return box

## The scribe's pointing hand, in one ink color. `blank` gives a same-size empty icon,
## so text doesn't shift when the hand comes and goes.
const HAND := [
	"XX..........",
	"XXXXXXXXXXX.",
	"XXXXXXXXXXXX",
	"XXXXXX......",
	"XXXXXXX.....",
	"XX.XXX......",
]

static func manicule(color: Color, blank: bool = false) -> Texture2D:
	var key := "hand_%s_%s" % [color.to_html(), blank]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(HAND[0].length() + 2, HAND.size(), false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	if not blank:
		for y in HAND.size():
			for x in HAND[y].length():
				if HAND[y][x] == "X":
					img.set_pixel(x, y, color)
		# The cuff
		for y in HAND.size():
			img.set_pixel(0, y, color.darkened(0.35))
	var out := img.duplicate()
	out.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
	_cache[key] = ImageTexture.create_from_image(out)
	return _cache[key]

## A small ink lozenge, for slider handles
static func lozenge(color: Color) -> Texture2D:
	var key := "loz_%s" % color.to_html()
	if _cache.has(key):
		return _cache[key]
	var rows := ["..X..", ".XXX.", "XXXXX", ".XXX.", "..X.."]
	var img := Image.create(5, 5, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 5:
		for x in 5:
			if rows[y][x] == "X":
				img.set_pixel(x, y, color)
	_cache[key] = ImageTexture.create_from_image(_upscale(img))
	return _cache[key]
