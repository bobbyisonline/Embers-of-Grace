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
