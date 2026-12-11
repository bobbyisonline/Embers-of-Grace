class_name TileArt
extends RefCounted

## Draws an exploration map from ASCII rows into one pixel-art texture.
## Each character is one 16x16 tile. See LEGEND for what each character means.

const TILE := 16

## Characters that block walking
const SOLID := "T~#RXDw+pagCbSrBWVPHmLcoviuth"

const LEGEND := {
	".": "grass", ",": "dry grass", "=": "mud road", "_": "dirt path",
	"T": "tree", "~": "water", "R": "thatch roof", "#": "house wall",
	"D": "door", "X": "plague-marked door", "+": "fence", "g": "grave",
	"C": "broken cart", "b": "barrel", "W": "well", "B": "thorn barricade",
	"r": "slate roof", "S": "stone wall", "V": "chapel door",
	"s": "stone floor", "f": "wood floor", "w": "dark wall",
	"p": "pallet", "a": "altar",
	"P": "bridge parapet", "H": "town wall", "m": "market stall", "L": "great lantern",
	"c": "crates and sacks", "o": "open grave", "v": "covered wagon", "i": "milestone",
	"u": "upturned boat", "t": "table", "h": "hearth",
}

static func is_solid(ch: String) -> bool:
	return SOLID.contains(ch)

static func build_texture(rows: Array) -> ImageTexture:
	var h := rows.size()
	var w: int = rows[0].length()
	var img := Image.create(w * TILE, h * TILE, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var row: String = rows[y]
		for x in range(w):
			var ch := row[x] if x < row.length() else "."
			_draw_tile(img, x, y, ch, rows)
	return ImageTexture.create_from_image(img)

static func _rng_for(x: int, y: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(x, y))
	return rng

static func _speckle(img: Image, ox: int, oy: int, base: Color, rng: RandomNumberGenerator, amount: int, spread: float) -> void:
	img.fill_rect(Rect2i(ox, oy, TILE, TILE), base)
	for i in range(amount):
		var px := ox + rng.randi_range(0, TILE - 1)
		var py := oy + rng.randi_range(0, TILE - 1)
		var c := base.lightened(spread) if rng.randf() > 0.5 else base.darkened(spread)
		img.set_pixel(px, py, c)

static func _neighbor(rows: Array, x: int, y: int) -> String:
	if y < 0 or y >= rows.size():
		return ""
	var row: String = rows[y]
	if x < 0 or x >= row.length():
		return ""
	return row[x]

static func _draw_tile(img: Image, x: int, y: int, ch: String, rows: Array) -> void:
	var ox := x * TILE
	var oy := y * TILE
	var rng := _rng_for(x, y)
	var grass := Color(0.3, 0.38, 0.2)
	match ch:
		".":
			_speckle(img, ox, oy, grass, rng, 30, 0.12)
			if rng.randf() < 0.3:
				img.set_pixel(ox + rng.randi_range(2, 13), oy + rng.randi_range(2, 13), Color(0.55, 0.5, 0.3))
		",":
			_speckle(img, ox, oy, Color(0.42, 0.4, 0.24), rng, 30, 0.12)
		"=":
			_speckle(img, ox, oy, Color(0.36, 0.28, 0.19), rng, 24, 0.1)
			if rng.randf() < 0.25:
				img.fill_rect(Rect2i(ox + rng.randi_range(1, 9), oy + rng.randi_range(2, 11), 5, 2), Color(0.25, 0.22, 0.2))
		"_":
			_speckle(img, ox, oy, Color(0.44, 0.36, 0.24), rng, 20, 0.1)
		"T":
			_speckle(img, ox, oy, grass.darkened(0.2), rng, 20, 0.1)
			img.fill_rect(Rect2i(ox + 6, oy + 10, 4, 6), Color(0.3, 0.2, 0.12))
			var leaf := Color(0.16, 0.26, 0.14).lightened(rng.randf() * 0.1)
			for dx in range(16):
				for dy in range(12):
					if Vector2(dx - 7.5, dy - 6).length() < 7.5:
						img.set_pixel(ox + dx, oy + dy, leaf if rng.randf() > 0.2 else leaf.lightened(0.15))
		"~":
			_speckle(img, ox, oy, Color(0.16, 0.24, 0.32), rng, 8, 0.1)
			for i in range(2):
				img.fill_rect(Rect2i(ox + rng.randi_range(0, 10), oy + rng.randi_range(1, 14), 5, 1), Color(0.35, 0.45, 0.55))
		"R", "r":
			var roof := Color(0.52, 0.41, 0.22) if ch == "R" else Color(0.28, 0.3, 0.36)
			img.fill_rect(Rect2i(ox, oy, TILE, TILE), roof)
			for i in range(0, TILE, 3):
				img.fill_rect(Rect2i(ox, oy + i, TILE, 1), roof.darkened(0.25))
			if _neighbor(rows, x, y - 1) != ch:
				img.fill_rect(Rect2i(ox, oy, TILE, 2), roof.darkened(0.45))
		"#":
			img.fill_rect(Rect2i(ox, oy, TILE, TILE), Color(0.74, 0.68, 0.55))
			img.fill_rect(Rect2i(ox, oy, 2, TILE), Color(0.3, 0.2, 0.12))
			img.fill_rect(Rect2i(ox, oy + 7, TILE, 2), Color(0.3, 0.2, 0.12))
			if rng.randf() < 0.3:
				img.fill_rect(Rect2i(ox + 6, oy + 2, 4, 4), Color(0.15, 0.12, 0.1))
		"S", "w":
			var stone := Color(0.48, 0.46, 0.44) if ch == "S" else Color(0.22, 0.21, 0.23)
			img.fill_rect(Rect2i(ox, oy, TILE, TILE), stone)
			for row_i in range(4):
				var shift := 0 if row_i % 2 == 0 else 4
				img.fill_rect(Rect2i(ox, oy + row_i * 4, TILE, 1), stone.darkened(0.3))
				img.fill_rect(Rect2i(ox + shift, oy + row_i * 4, 1, 4), stone.darkened(0.3))
				img.fill_rect(Rect2i(ox + shift + 8, oy + row_i * 4, 1, 4), stone.darkened(0.3))
		"D", "X", "V":
			var wall := Color(0.74, 0.68, 0.55) if ch != "V" else Color(0.48, 0.46, 0.44)
			img.fill_rect(Rect2i(ox, oy, TILE, TILE), wall)
			img.fill_rect(Rect2i(ox + 3, oy + 2, 10, 14), Color(0.32, 0.2, 0.11))
			img.fill_rect(Rect2i(ox + 7, oy + 2, 1, 14), Color(0.22, 0.14, 0.08))
			if ch == "X":
				img.fill_rect(Rect2i(ox + 7, oy + 4, 2, 9), Color(0.7, 0.08, 0.06))
				img.fill_rect(Rect2i(ox + 4, oy + 7, 8, 2), Color(0.7, 0.08, 0.06))
		"+":
			_speckle(img, ox, oy, grass, rng, 20, 0.12)
			img.fill_rect(Rect2i(ox, oy + 6, TILE, 2), Color(0.4, 0.28, 0.16))
			img.fill_rect(Rect2i(ox, oy + 11, TILE, 2), Color(0.4, 0.28, 0.16))
			img.fill_rect(Rect2i(ox + 2, oy + 3, 2, 12), Color(0.32, 0.22, 0.12))
			img.fill_rect(Rect2i(ox + 12, oy + 3, 2, 12), Color(0.32, 0.22, 0.12))
		"g":
			_speckle(img, ox, oy, grass.darkened(0.1), rng, 20, 0.12)
			img.fill_rect(Rect2i(ox + 2, oy + 7, 12, 7), Color(0.34, 0.25, 0.17))
			img.fill_rect(Rect2i(ox + 7, oy + 1, 2, 8), Color(0.5, 0.4, 0.3))
			img.fill_rect(Rect2i(ox + 5, oy + 3, 6, 2), Color(0.5, 0.4, 0.3))
		"C":
			_speckle(img, ox, oy, Color(0.36, 0.28, 0.19), rng, 20, 0.1)
			img.fill_rect(Rect2i(ox + 1, oy + 4, 14, 8), Color(0.45, 0.32, 0.18))
			img.fill_rect(Rect2i(ox + 1, oy + 7, 14, 1), Color(0.3, 0.2, 0.1))
			for dx in range(6):
				for dy in range(6):
					if Vector2(dx - 2.5, dy - 2.5).length() < 3:
						img.set_pixel(ox + 9 + dx, oy + 9 + dy, Color(0.28, 0.2, 0.12))
		"b":
			_speckle(img, ox, oy, grass, rng, 20, 0.12)
			img.fill_rect(Rect2i(ox + 3, oy + 2, 10, 13), Color(0.45, 0.3, 0.16))
			img.fill_rect(Rect2i(ox + 3, oy + 5, 10, 1), Color(0.3, 0.3, 0.32))
			img.fill_rect(Rect2i(ox + 3, oy + 11, 10, 1), Color(0.3, 0.3, 0.32))
		"W":
			_speckle(img, ox, oy, Color(0.44, 0.36, 0.24), rng, 20, 0.1)
			img.fill_rect(Rect2i(ox + 1, oy + 3, 14, 12), Color(0.5, 0.48, 0.45))
			img.fill_rect(Rect2i(ox + 4, oy + 5, 8, 7), Color(0.06, 0.07, 0.1))
		"B":
			_speckle(img, ox, oy, Color(0.36, 0.28, 0.19), rng, 20, 0.1)
			for i in range(14):
				var px := ox + rng.randi_range(0, 13)
				var py := oy + rng.randi_range(2, 13)
				img.fill_rect(Rect2i(px, py, 3, 1), Color(0.22, 0.16, 0.1))
				img.fill_rect(Rect2i(px + 1, py - 1, 1, 3), Color(0.22, 0.16, 0.1))
		"s":
			img.fill_rect(Rect2i(ox, oy, TILE, TILE), Color(0.36, 0.35, 0.36))
			img.fill_rect(Rect2i(ox, oy + 15, TILE, 1), Color(0.26, 0.25, 0.27))
			img.fill_rect(Rect2i(ox + 15, oy, 1, TILE), Color(0.26, 0.25, 0.27))
			if rng.randf() < 0.3:
				img.set_pixel(ox + rng.randi_range(1, 14), oy + rng.randi_range(1, 14), Color(0.3, 0.29, 0.3))
		"f":
			img.fill_rect(Rect2i(ox, oy, TILE, TILE), Color(0.38, 0.27, 0.16))
			for i in range(0, TILE, 4):
				img.fill_rect(Rect2i(ox, oy + i, TILE, 1), Color(0.28, 0.19, 0.11))
		"p":
			img.fill_rect(Rect2i(ox, oy, TILE, TILE), Color(0.36, 0.35, 0.36))
			img.fill_rect(Rect2i(ox + 1, oy + 3, 14, 11), Color(0.6, 0.5, 0.3))
			img.fill_rect(Rect2i(ox + 4, oy + 4, 10, 8), Color(0.66, 0.64, 0.58))
		"a":
			img.fill_rect(Rect2i(ox, oy, TILE, TILE), Color(0.36, 0.35, 0.36))
			img.fill_rect(Rect2i(ox, oy + 3, TILE, 12), Color(0.55, 0.53, 0.5))
			img.fill_rect(Rect2i(ox, oy + 3, TILE, 4), Color(0.9, 0.88, 0.82))
			img.fill_rect(Rect2i(ox + 7, oy, 2, 3), Color(1.0, 0.85, 0.4))
		_:
			_speckle(img, ox, oy, grass, rng, 30, 0.12)
