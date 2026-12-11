class_name WorldArt
extends RefCounted

## Paints a map (ASCII rows, one character per 16px tile; see TileArt.LEGEND).
##
## The ground is painted per pixel: neighbouring kinds of ground blend along
## noisy, natural edges; grass gets tufts and wildflowers, the mud road ruts and
## puddles, water shallows and a foam line. Everything that stands up (trees,
## buildings, wells, carts, fences, graves, pews...) becomes its own shaded sprite,
## drawn with the same renderer as the characters, so characters can pass behind
## them. Each standing thing casts a shadow down and to the right.
##
## build(rows) returns:
##   ground:  Image, map-sized
##   objects: [{ "image": Image, "base": Vector2 }]  base = bottom-centre in map pixels

const TILE := 16
const BLEND := ".,=_~"           # ground that blends into its neighbours
const FLOORS := "sf"             # indoor floors, crisp edges
const BUILDING := "R#DXrSV"

const GRASS := "#5f7d3d"
const DRY := "#8b8549"
const MUD := "#6b4f35"
const PATH := "#8a724f"
const WATER := "#2f6276"
const STONE_FLOOR := "#6e6862"
const WOOD_FLOOR := "#6b4a2e"
const CHAPEL_WALL := "#57505a"

static var _tree_cache: Dictionary = {}

static func build(rows: Array) -> Dictionary:
	var map := _Map.new(rows)
	var objects: Array = []
	var shadows: Array = []
	_collect_objects(map, objects, shadows)
	var ground := _paint_ground(map, shadows)
	return {"ground": ground, "objects": objects}

## Ground and objects in one image, objects sorted back to front (for battle maps)
static func flatten(art: Dictionary) -> Image:
	var img: Image = art.ground.duplicate()
	var objs: Array = art.objects.duplicate()
	objs.sort_custom(func(a, b): return a.base.y < b.base.y)
	for o in objs:
		var oi: Image = o.image
		var pos := Vector2i(int(round(o.base.x - oi.get_width() / 2.0)), int(round(o.base.y - oi.get_height() + CharacterArt.FEET_GAP)))
		img.blend_rect(oi, Rect2i(Vector2i.ZERO, oi.get_size()), pos)
	return img

## Where an object image's top-left goes, so its base lands on `base`
static func object_offset(image: Image) -> Vector2:
	return Vector2(-image.get_width() / 2.0, -(image.get_height() - CharacterArt.FEET_GAP))

# --- Map access ------------------------------------------------------------

class _Map:
	var rows: Array
	var w: int
	var h: int
	var under: Array = []   # the ground under each tile

	func _init(r: Array) -> void:
		rows = r
		h = r.size()
		w = r[0].length()
		for y in h:
			var line: Array = []
			for x in w:
				line.append(_ground_for(x, y))
			under.append(line)

	func at(x: int, y: int) -> String:
		if y < 0 or y >= h or x < 0 or x >= w:
			return ""
		var row: String = rows[y]
		return row[x] if x < row.length() else "."

	func under_at(x: int, y: int) -> String:
		x = clampi(x, 0, w - 1)
		y = clampi(y, 0, h - 1)
		return under[y][x]

	func _ground_for(x: int, y: int) -> String:
		var ch := at(x, y)
		if WorldArt.BLEND.contains(ch) or WorldArt.FLOORS.contains(ch) or ch == "w":
			return ch
		if ch == "p" or ch == "a":
			return "s"
		# Standing things sit on whatever ground surrounds them (not water)
		var counts := {}
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var n := at(x + dx, y + dy)
				if n != "" and (n in [".", ",", "=", "_", "s", "f"]):
					counts[n] = counts.get(n, 0) + (3 if abs(dx) + abs(dy) <= 1 else 1)
		var best := "."
		var most := 0
		for k in counts:
			if counts[k] > most:
				most = counts[k]
				best = k
		return best

# --- Ground ----------------------------------------------------------------

static func _noise(seed_value: int, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.frequency = freq
	return n

static func _paint_ground(map: _Map, shadows: Array) -> Image:
	var W := map.w * TILE
	var H := map.h * TILE
	var edge_x := _noise(13, 0.11)
	var edge_y := _noise(14, 0.11)
	var patch := _noise(21, 0.03)
	var micro := _noise(22, 0.32)
	var streak := _noise(23, 0.09)
	var puddle := _noise(24, 0.045)
	var glint := _noise(25, 0.2)

	var mats := {
		".": CharacterArt.mat(Color(GRASS), "hair"),
		",": CharacterArt.mat(Color(DRY), "hair"),
		"=": CharacterArt.mat(Color(MUD), "leather"),
		"_": CharacterArt.mat(Color(PATH), "leather"),
		"~": CharacterArt.mat(Color(WATER), "metal"),
		"s": CharacterArt.mat(Color(STONE_FLOOR), "cloth"),
		"f": CharacterArt.mat(Color(WOOD_FLOOR), "wood"),
		"w": CharacterArt.mat(Color(CHAPEL_WALL), "cloth"),
	}
	var puddle_mat := CharacterArt.mat(Color("#3e5866"), "metal")

	var n := W * H
	var terr := PackedByteArray()
	terr.resize(n)
	var tone := PackedInt32Array()
	tone.resize(n)
	var override := {}
	var codes := ".,=_~sfw"

	# 1. Which ground is under each pixel, with natural, noisy borders
	for py in H:
		for px in W:
			var own: String = map.under[py / TILE][px / TILE]
			if own == ",":
				own = "."
			var t := own
			if BLEND.contains(own):
				var qx := int(px + edge_x.get_noise_2d(px, py) * 4.5) / TILE
				var qy := int(py + edge_y.get_noise_2d(px, py) * 4.5) / TILE
				var c2 := map.under_at(qx, qy)
				if c2 == ",":
					c2 = "."
				if BLEND.contains(c2):
					t = c2
			if t == "." and _dry_here(map, px, py, patch):
				t = ","
			terr[py * W + px] = codes.find(t)

	# 2. Base tones per kind of ground
	var water_depth := _water_depth(map, terr, W, H, codes.find("~"))
	for py in H:
		for px in W:
			var i := py * W + px
			var t: String = codes[terr[i]]
			var v := 2
			match t:
				".", ",":
					var p := patch.get_noise_2d(px, py)
					v = 2 + (1 if p > 0.3 else 0)
					var m := micro.get_noise_2d(px, py)
					if m > 0.55:
						v += 1
					elif m < -0.5:
						v -= 1
					v = clampi(v, 1, 3)
				"=":
					var horiz := map.under_at(px / TILE - 1, py / TILE) == "=" or map.under_at(px / TILE + 1, py / TILE) == "="
					var s := streak.get_noise_2d(px * 0.3, py * 1.6) if horiz else streak.get_noise_2d(px * 1.6, py * 0.3)
					v = 2
					if s < -0.32:
						v = 1
					elif s > 0.42:
						v = 3
					if CharacterArt._h(px, py) % 7 == 0:
						v -= 1
					var pv := puddle.get_noise_2d(px * 0.6, py * 1.4)
					if pv > 0.47:
						# Standing water in the ruts, a lighter lip where it catches the sky
						var edge := puddle.get_noise_2d(px * 0.6, (py - 1) * 1.4) <= 0.47
						override[i] = puddle_mat.ramp[3 if edge else 1]
				"_":
					var p := patch.get_noise_2d(px * 1.5, py * 1.5)
					v = 2 + (1 if p > 0.4 else 0) - (1 if p < -0.4 else 0)
					if CharacterArt._h(px, py) % 9 == 0:
						v -= 1
				"~":
					var d: float = water_depth[i]
					if d < 1.2:
						override[i] = Color("#9fc4c0")
					elif d < 3.5:
						v = 3
					elif d < 7.0:
						v = 2
					else:
						v = 1
					if glint.get_noise_2d(px * 0.35, py * 1.4) > 0.55 and d >= 1.2:
						v += 1
				"s":
					v = _flagstone(px, py)
				"f":
					v = 2 - (1 if py % 4 == 0 else 0) + (1 if CharacterArt._h(px / 16, py / 4) % 4 == 0 else 0)
				"w":
					v = _chapel_wall(map, px, py)
			tone[i] = v

	# 3. Ruts and banks: the road sits a little lower than the grass beside it
	var rimmed := tone.duplicate()
	var grass_codes := [codes.find("."), codes.find(",")]
	for py in range(1, H - 1):
		for px in range(1, W - 1):
			var i := py * W + px
			var c: int = terr[i]
			var t: String = codes[c]
			if t == "=" or t == "_":
				for j in [i - 1, i + 1, i - W, i + W]:
					if terr[j] in grass_codes:
						rimmed[i] = tone[i] - 1
						break
			elif t == "." or t == ",":
				for j in [i - 1, i + 1, i - W, i + W]:
					if codes[terr[j]] == "~":
						rimmed[i] = tone[i] - 1
						break
	tone = rimmed

	# 4. Tufts, wildflowers and pebbles
	var flowers := [Color("#ece4cc"), Color("#e6c45a"), Color("#a98cc8"), Color("#c8584a")]
	for py in range(2, H - 2):
		for px in range(2, W - 2):
			var i := py * W + px
			var t: String = codes[terr[i]]
			var hsh := CharacterArt._h(px * 3, py * 5)
			if t == "." or t == ",":
				if hsh % 43 == 0:
					tone[i - W - 1] += 1
					tone[i - W + 1] += 1
					tone[i + W] -= 1
					if t == ",":
						tone[i - 2 * W] += 1
				elif hsh % 317 == 1 and t == ".":
					override[i] = flowers[hsh % flowers.size()]
					tone[i + W] -= 1
			elif (t == "=" or t == "_") and hsh % 89 == 0 and not override.has(i):
				tone[i] += 1
				tone[i + W + 1] -= 1

	# 5. Shadows of trees, buildings and props: down and to the right
	var shade := PackedInt32Array()
	shade.resize(n)
	for s in shadows:
		_apply_shadow(shade, s, W, H)

	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for py in H:
		for px in W:
			var i := py * W + px
			var m: Dictionary = mats[codes[terr[i]]]
			var c: Color
			if override.has(i):
				c = override[i]
				if shade[i] < 0:
					c = c.darkened(0.25 * -shade[i])
			else:
				c = m.ramp[clampi(tone[i] + shade[i], 0, 4)]
			img.set_pixel(px, py, c)
	return img

## Sun-dried grass: round, soft-edged patches centred on "," tiles
static func _dry_here(map: _Map, px: int, py: int, patch: FastNoiseLite) -> bool:
	var tx := px / TILE
	var ty := py / TILE
	var best := 99.0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if map.at(tx + dx, ty + dy) == ",":
				var c := Vector2((tx + dx + 0.5) * TILE, (ty + dy + 0.5) * TILE)
				best = min(best, c.distance_to(Vector2(px, py)))
	if best > 20.0:
		return false
	var wobble := patch.get_noise_2d(px * 4.0, py * 4.0) * 5.0
	return best + wobble < 10.0

static func _water_depth(map: _Map, terr: PackedByteArray, W: int, H: int, water_code: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(W * H)
	for py in H:
		for px in W:
			var i := py * W + px
			if terr[i] != water_code:
				continue
			# Distance to the nearest land pixel, searching a small square
			var best := 12.0
			for r in range(1, 12):
				var found := false
				for d in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r),
						Vector2i(r, r), Vector2i(-r, r), Vector2i(r, -r), Vector2i(-r, -r)]:
					var x: int = px + d.x
					var y: int = py + d.y
					if x < 0 or y < 0 or x >= W or y >= H:
						continue
					if terr[y * W + x] != water_code:
						best = Vector2(d).length()
						found = true
						break
				if found:
					break
			# The north bank throws a shadow onto the water
			if py >= 3 and terr[(py - 3) * W + px] != water_code:
				best = min(best, 5.0)
			out[i] = best
	return out

static func _flagstone(px: int, py: int) -> int:
	# Large worn slabs in offset courses; a few lighter or darker than the rest
	var row := py / 12
	var shift := 8 if row % 2 == 1 else 0
	var col := (px + shift) / 16
	var lx := (px + shift) % 16
	var ly := py % 12
	if lx == 0 or ly == 0:
		return 1
	var h := CharacterArt._h(col, row) % 5
	var v := 2
	if h == 0:
		v = 1
	elif h == 1:
		v = 3
	if CharacterArt._h(px, py) % 17 == 0:
		v -= 1
	return clampi(v, 1, 3)

static func _chapel_wall(map: _Map, px: int, py: int) -> int:
	var tx := px / TILE
	var ty := py / TILE
	var ly := py % TILE
	var south := map.at(tx, ty + 1)
	if south != "" and south != "w":
		# The inside face of the wall, seen from the room: stone courses
		if ly < 5:
			return 0
		var row := (ly - 5) / 4
		var off := 4 if row % 2 == 1 else 0
		if (ly - 5) % 4 == 0 or (px + off) % 8 == 0:
			return 1
		return 2 + (1 if ly == 6 else 0)
	# Wall tops: dark, with a lit lip on the edge facing the room
	var inner := false
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		var n := map.at((px + d.x) / TILE, (py + d.y) / TILE)
		if n != "" and n != "w":
			inner = true
	return 1 if inner else 0

static func _apply_shadow(shade: PackedInt32Array, s: Dictionary, W: int, H: int) -> void:
	if s.get("t", "") == "e":
		var c: Vector2 = s.c
		var r: Vector2 = s.r
		for y in range(int(c.y - r.y) - 1, int(c.y + r.y) + 2):
			for x in range(int(c.x - r.x) - 1, int(c.x + r.x) + 2):
				if x < 0 or y < 0 or x >= W or y >= H:
					continue
				var dx := (x + 0.5 - c.x) / r.x
				var dy := (y + 0.5 - c.y) / r.y
				var d := dx * dx + dy * dy
				if d <= 1.0:
					var i := y * W + x
					shade[i] = min(shade[i], -2 if d < 0.4 else -1)
	else:
		var rect: Rect2i = s.rect
		for y in range(max(0, rect.position.y), min(H, rect.end.y)):
			for x in range(max(0, rect.position.x), min(W, rect.end.x)):
				var i := y * W + x
				shade[i] = min(shade[i], int(s.get("depth", -1)))

# --- Standing objects ------------------------------------------------------

static func _collect_objects(map: _Map, objects: Array, shadows: Array) -> void:
	var seen := {}
	for y in map.h:
		for x in map.w:
			var ch := map.at(x, y)
			var key := Vector2i(x, y)
			if seen.has(key):
				continue
			var cx := (x + 0.5) * TILE
			var bottom := float(y + 1) * TILE
			match ch:
				"T":
					var v := CharacterArt._h(x, y) % 6
					var jitter := float(CharacterArt._h(x + 5, y) % 5) - 2.0
					var base := Vector2(cx + jitter, bottom - 2.0)
					objects.append({"image": _tree(v), "base": base})
					shadows.append({"t": "e", "c": base + Vector2(4, 0), "r": Vector2(10, 4.2)})
				"b":
					var base := Vector2(cx, bottom - 2.0)
					objects.append({"image": _render(_barrel(), Vector2i(16, 20)), "base": base})
					shadows.append({"t": "e", "c": base + Vector2(3, 0), "r": Vector2(6, 2.5)})
				"W":
					var base := Vector2(cx, bottom - 1.0)
					objects.append({"image": _render(_well(), Vector2i(32, 38)), "base": base})
					shadows.append({"t": "e", "c": base + Vector2(4, -2), "r": Vector2(11, 5)})
				"C":
					var base := Vector2(cx, bottom - 2.0)
					objects.append({"image": _render(_cart(), Vector2i(40, 28)), "base": base})
					shadows.append({"t": "e", "c": base + Vector2(3, -2), "r": Vector2(13, 4)})
				"g":
					var base := Vector2(cx, bottom - 3.0)
					objects.append({"image": _render(_grave(CharacterArt._h(x, y)), Vector2i(16, 24)), "base": base})
					shadows.append({"t": "e", "c": base + Vector2(2, 0), "r": Vector2(6, 2.5)})
				"B":
					var base := Vector2(cx, bottom - 2.0)
					objects.append({"image": _render(_barricade(CharacterArt._h(x, y)), Vector2i(24, 24)), "base": base})
					shadows.append({"t": "e", "c": base + Vector2(3, 0), "r": Vector2(9, 3)})
				"+":
					var horiz := map.at(x - 1, y) == "+" or map.at(x + 1, y) == "+"
					var vert := map.at(x, y - 1) == "+" or map.at(x, y + 1) == "+"
					var base := Vector2(cx, bottom - 3.0)
					var right := map.at(x + 1, y) == "+"
					var up := map.at(x, y - 1) == "+"
					objects.append({"image": _render(_fence(horiz, vert, right, up), Vector2i(24, 40)), "base": base})
				"L":
					var base := Vector2(cx, bottom - 2.0)
					objects.append({"image": _render(_lantern(), Vector2i(40, 54)), "base": base})
					shadows.append({"t": "e", "c": base + Vector2(3, 0), "r": Vector2(6, 2.5)})
				"c":
					var base := Vector2(cx, bottom - 2.0)
					objects.append({"image": _render(_crates(CharacterArt._h(x, y)), Vector2i(20, 24)), "base": base})
					shadows.append({"t": "e", "c": base + Vector2(3, 0), "r": Vector2(8, 3)})
				"o":
					var base := Vector2(cx, bottom - 2.0)
					objects.append({"image": _render(_open_grave(CharacterArt._h(x, y)), Vector2i(20, 22)), "base": base})
				"i":
					var base := Vector2(cx, bottom - 3.0)
					objects.append({"image": _render(_milestone(), Vector2i(16, 22)), "base": base})
					shadows.append({"t": "e", "c": base + Vector2(3, 0), "r": Vector2(6, 2.5)})
				"P":
					var base := Vector2(cx, bottom - 1.0)
					objects.append({"image": _render(_parapet(map.at(x, y + 1) == "P"), Vector2i(16, 26)), "base": base})
				"H", "m", "v", "u", "t", "h":
					if ch == "H" and map.at(x, y + 1) == "H":
						continue   # a thick wall is drawn once, from its front row
					var run := 0
					while map.at(x + run, y) == ch:
						seen[Vector2i(x + run, y)] = true
						run += 1
					var mid := (x + run / 2.0) * TILE
					var base := Vector2(mid, bottom - 2.0)
					var shapes: Array = []
					var tall := 40
					match ch:
						"H": shapes = _town_wall(run)
						"m": shapes = _stall(run, x / 3 + y)
						"v": shapes = _wagon(run)
						"u": shapes = _boat(run)
						"t": shapes = _table(run)
						"h": shapes = _hearth(run)
					if ch == "H":
						base.y = bottom
						tall = 46
					objects.append({"image": _render(shapes, Vector2i(run * TILE + (2 if ch == "H" else 10), tall)), "base": base})
					if ch in ["m", "v", "u", "t"]:
						shadows.append({"t": "e", "c": base + Vector2(4, -1), "r": Vector2(run * 8.0, 4)})
				"p", "a":
					var run := 0
					while map.at(x + run, y) == ch:
						seen[Vector2i(x + run, y)] = true
						run += 1
					var mid := (x + run / 2.0) * TILE
					if ch == "p":
						var base := Vector2(mid, bottom - 2.0)
						objects.append({"image": _render(_pew(run), Vector2i(run * TILE + 6, 24)), "base": base})
						shadows.append({"rect": Rect2i(int(mid - run * 8) + 2, int(bottom - 3), run * TILE, 3)})
					else:
						var base := Vector2(mid, bottom - 1.0)
						objects.append({"image": _render(_altar(run), Vector2i(run * TILE + 6, 34)), "base": base})
				_:
					if BUILDING.contains(ch):
						_building(map, x, y, seen, objects, shadows)

static func _render(shapes: Array, fs: Vector2i) -> Image:
	return CharacterArt.render(shapes, fs)

static func _m(hex: String, kind: String = "cloth") -> Dictionary:
	return CharacterArt.mat(Color(hex), kind)

# Trees ----------------------------------------------------------------------

static func _tree(variant: int) -> Image:
	if _tree_cache.has(variant):
		return _tree_cache[variant]
	var A := CharacterArt
	var s: Array = []
	var fs := Vector2i(40, 46)
	var bark := _m("#5c4232", "wood")
	var leaves := ["#41692f", "#4b7334", "#3b6136", "#56793b", "#45692f", "#2f5236"]
	var leaf := _m(leaves[variant], "hair")
	var rng := RandomNumberGenerator.new()
	rng.seed = variant * 977 + 13
	s.append(A.taper(0, -14, 1.6, 0, 2.6, bark, 1, {"pattern": "bark"}))
	s.append(A.ellipse(-2.6, -0.8, 2.2, 1.1, bark, 1.1))
	s.append(A.ellipse(2.8, -0.8, 2.2, 1.1, bark, 1.1))
	if variant == 5:
		# A dark pine among the oaks
		for i in 4:
			var y := -10.0 - i * 7.0
			var w := 11.0 - i * 2.4
			s.append(A.taper(0, y - 9.0, 1.0, y, w, leaf, 3.0 + i * 0.1, {"pattern": "leaf"}))
	else:
		var cy := -24.0 + rng.randf_range(-1.5, 1.5)
		var big := 1.0 + rng.randf_range(-0.08, 0.12)
		var clumps := [
			[-7.0, cy + 3.0, 7.5, 6.5, 2.0], [7.0, cy + 2.0, 7.5, 6.5, 2.0],
			[0.0, cy + 6.5, 8.5, 5.5, 2.6],
			[-5.0, cy - 3.0, 7.0, 6.0, 3.0], [5.0, cy - 4.0, 7.0, 6.0, 3.0],
			[0.0, cy - 8.0, 7.0, 5.5, 3.4],
			[-3.0, cy - 9.0, 4.0, 3.0, 3.6],
		]
		for c in clumps:
			var jx := rng.randf_range(-1.2, 1.2)
			var jy := rng.randf_range(-1.0, 1.0)
			s.append(A.ellipse((c[0] + jx) * big, c[1] + jy, c[2] * big, c[3] * big, leaf, c[4], {"pattern": "leaf"}))
	var img := A.render(s, fs)
	_tree_cache[variant] = img
	return img

# Buildings --------------------------------------------------------------------

static func _building(map: _Map, sx: int, sy: int, seen: Dictionary, objects: Array, shadows: Array) -> void:
	# Flood-fill the building's tiles
	var stack: Array = [Vector2i(sx, sy)]
	var tiles: Array = []
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if seen.has(p) or not BUILDING.contains(map.at(p.x, p.y)) or map.at(p.x, p.y) == "":
			continue
		seen[p] = true
		tiles.append(p)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			stack.append(p + d)
	var x0 := 9999
	var y0 := 9999
	var x1 := -1
	var y1 := -1
	for p in tiles:
		x0 = min(x0, p.x)
		y0 = min(y0, p.y)
		x1 = max(x1, p.x)
		y1 = max(y1, p.y)
	var cols := x1 - x0 + 1
	var roof_rows := 0
	var wall_rows := 0
	var stone := false
	var doors: Array = []
	for y in range(y0, y1 + 1):
		var is_roof := false
		for x in range(x0, x1 + 1):
			var ch := map.at(x, y)
			if ch == "R" or ch == "r":
				is_roof = true
			if ch == "S" or ch == "r" or ch == "V":
				stone = true
			if ch in ["D", "X", "V"]:
				doors.append([x - x0, ch])
		if is_roof:
			roof_rows += 1
		else:
			wall_rows += 1
	var W := cols * TILE
	var fs := Vector2i(W + 14, (roof_rows + wall_rows) * TILE + 18)
	var shapes := _house(cols, roof_rows, wall_rows, doors, stone, CharacterArt._h(sx, sy))
	var base := Vector2((x0 + cols / 2.0) * TILE, (y1 + 1) * TILE - 1.0)
	objects.append({"image": _render(shapes, fs), "base": base})
	var left := x0 * TILE
	var top := y0 * TILE
	var bottom := (y1 + 1) * TILE
	shadows.append({"rect": Rect2i(left + W + 4, top + 10, 6, bottom - top - 8)})
	shadows.append({"rect": Rect2i(left + 6, bottom - 1, W + 4, 4)})
	shadows.append({"rect": Rect2i(left + 2, bottom - 1, W + 2, 2), "depth": -2})

static func _house(cols: int, roof_rows: int, wall_rows: int, doors: Array, stone: bool, seed_value: int) -> Array:
	var A := CharacterArt
	var s: Array = []
	var W := float(cols * TILE)
	var wall_h := float(wall_rows * TILE)
	var roof_top := -float((roof_rows + wall_rows) * TILE) + 2.0
	var hw := W / 2.0

	var wall := _m("#8f8984", "cloth") if stone else _m("#dccca6", "cloth")
	var timber := _m("#4a3224", "wood")
	var roof := _m("#56606e", "cloth") if stone else _m("#b48c4c", "hair")
	var glass := _m("#1d1b24", "metal")
	var shutter := _m("#5e4a36", "wood")
	var door_wood := _m("#5c3c24", "wood")
	var sill := _m("#7a6450", "wood")

	# Walls, darkened under the eaves and along the ground
	s.append(A.box(-hw, -wall_h, hw, 0, wall, 1.0, {"flat": true, "pattern": "rubble" if stone else ""}))
	s.append(A.box(-hw, -wall_h, hw, -wall_h + 5.0, wall, 1.1, {"flat": true, "tone": -1, "pattern": "rubble" if stone else ""}))
	s.append(A.box(-hw, -2.0, hw, 0, wall, 1.1, {"flat": true, "tone": -1}))

	var door_cols := {}
	for d in doors:
		door_cols[d[0]] = d[1]

	if not stone:
		# Timber frame: corner posts, a post at every bay, a mid rail, and braces
		var mid := -wall_h * 0.5
		for i in range(cols + 1):
			var x: float = clamp(-hw + i * TILE, -hw + 1.0, hw - 1.0)
			s.append(A.box(x - 1.0, -wall_h, x + 1.0, 0, timber, 1.5))
		s.append(A.box(-hw, mid - 1.0, hw, mid + 1.0, timber, 1.5))
		s.append(A.box(-hw, -3.5, hw, -1.5, timber, 1.5))
		for i in cols:
			if door_cols.has(i):
				continue
			if (i + seed_value) % 3 == 0:
				var bx := -hw + i * TILE
				s.append(A.line(Vector2(bx + 2.0, -3.0), Vector2(bx + 14.0, mid + 1.0), 1.4, timber, 1.45))

	# Windows in the upper half of bays without doors
	for i in cols:
		if door_cols.has(i):
			continue
		if stone:
			if i % 2 == 1 or cols <= 3:
				var cx := -hw + i * TILE + 8.0
				s.append(A.box(cx - 2.0, -wall_h + 4.0, cx + 2.0, -wall_h + 12.0, glass, 2.0))
				s.append(A.ellipse(cx, -wall_h + 4.0, 2.0, 1.8, glass, 2.0))
				s.append(A.px(int(floor(cx)) - 1, int(-wall_h + 7.0), Color("#7a3a52"), 2.5))
				s.append(A.px(int(floor(cx)), int(-wall_h + 9.0), Color("#3a5a8a"), 2.5))
			continue
		if (i + seed_value) % 3 == 0:
			continue
		var cx := -hw + i * TILE + 8.0
		var wy := -wall_h + 4.0
		s.append(A.box(cx - 3.0, wy, cx + 3.0, wy + 5.0, glass, 2.0))
		s.append(A.box(cx - 0.5, wy, cx + 0.5, wy + 5.0, timber, 2.05, {"flat": true}))
		s.append(A.box(cx - 5.5, wy - 0.5, cx - 3.0, wy + 5.5, shutter, 2.1, {"pattern": "planks"}))
		s.append(A.box(cx + 3.0, wy - 0.5, cx + 5.5, wy + 5.5, shutter, 2.1, {"pattern": "planks"}))
		s.append(A.box(cx - 4.0, wy + 5.0, cx + 4.0, wy + 6.5, sill, 2.2))

	# Doors
	for d in doors:
		var cx: float = -hw + d[0] * TILE + 8.0
		var kind: String = d[1]
		if kind == "V":
			var arch := _m("#a49e96", "cloth")
			s.append(A.box(cx - 6.5, -15.0, cx + 6.5, 0, arch, 1.9, {"pattern": "brick"}))
			s.append(A.ellipse(cx, -15.0, 6.5, 4.5, arch, 1.9, {"pattern": "brick"}))
			s.append(A.box(cx - 5.0, -14.0, cx + 5.0, 0, door_wood, 2.0, {"pattern": "planks"}))
			s.append(A.ellipse(cx, -14.0, 5.0, 3.5, door_wood, 2.0, {"pattern": "planks"}))
			s.append(A.px(int(floor(cx)) + 2, -7, Color("#c9a659"), 2.5))
		else:
			s.append(A.box(cx - 6.0, -14.0, cx + 6.0, 0, timber, 1.9))
			s.append(A.box(cx - 4.5, -12.5, cx + 4.5, 0, door_wood, 2.0, {"pattern": "planks"}))
			s.append(A.px(int(floor(cx)) + 2, -6, Color("#2a1a12"), 2.5))
			if kind == "X":
				# The plague cross, daubed in red, running
				var paint := _m("#a3241a", "cloth")
				s.append(A.box(cx - 1.0, -11.5, cx + 1.0, -1.5, paint, 2.3, {"flat": true}))
				s.append(A.box(cx - 4.0, -8.5, cx + 4.0, -6.5, paint, 2.3, {"flat": true}))
				s.append(A.px(int(floor(cx)) - 3, -6, Color("#7a1a12"), 2.4))
				s.append(A.px(int(floor(cx)) + 3, -5, Color("#7a1a12"), 2.4))
				s.append(A.px(int(floor(cx)), -1, Color("#7a1a12"), 2.4))

	# Roof: front slope from ridge to a deep eave hanging over the wall
	var eave_y := -wall_h + 5.0
	s.append(A.taper(0, roof_top, hw - 2.0, eave_y, hw + 5.0, roof, 4.0, {"pattern": "slate" if stone else "thatch"}))
	s.append(A.box(-hw + 1.0, roof_top - 1.0, hw - 1.0, roof_top + 2.5, roof, 4.1, {"tone": 1}))
	s.append(A.box(-hw - 4.5, eave_y - 2.5, hw + 4.5, eave_y, roof, 4.2, {"tone": -1}))

	if stone:
		# A bell-cote on the ridge, with a cross
		var stonem := _m("#9a948c", "cloth")
		s.append(A.box(-4.5, roof_top - 13.0, 4.5, roof_top + 2.0, stonem, 4.5, {"pattern": "brick"}))
		s.append(A.box(-2.0, roof_top - 10.0, 2.0, roof_top - 4.0, glass, 4.6))
		s.append(A.ellipse(0, roof_top - 10.0, 2.0, 1.5, glass, 4.6))
		s.append(A.px(0, roof_top - 6, Color("#c9a659"), 4.7))
		s.append(A.taper(0, roof_top - 17.0, 0.5, roof_top - 12.5, 6.0, roof, 4.7))
		var gold := _m("#c9a659", "metal")
		s.append(A.box(-0.5, roof_top - 22.0, 0.5, roof_top - 16.5, gold, 4.8, {"flat": true}))
		s.append(A.box(-2.0, roof_top - 20.5, 2.0, roof_top - 19.5, gold, 4.8, {"flat": true}))
	elif seed_value % 2 == 0:
		var brick := _m("#7d6a5e", "cloth")
		var x := hw - 10.0
		s.append(A.box(x - 2.5, roof_top - 5.0, x + 2.5, roof_top + 7.0, brick, 4.5, {"pattern": "brick"}))
		s.append(A.box(x - 3.0, roof_top - 6.0, x + 3.0, roof_top - 4.5, brick, 4.6, {"tone": 1}))
	return s

# Props ---------------------------------------------------------------------

static func _barrel() -> Array:
	var A := CharacterArt
	var wood := _m("#7c5634", "wood")
	var iron := _m("#4c4c54", "metal")
	return [
		A.box(-5.0, -12.0, 5.0, 0, wood, 1.0, {"pattern": "planks"}),
		A.box(-5.2, -10.5, 5.2, -9.0, iron, 1.1),
		A.box(-5.2, -3.5, 5.2, -2.0, iron, 1.1),
		A.ellipse(0, -12.0, 5.0, 1.8, wood, 1.2, {"tone": 1}),
		A.ellipse(0, -12.0, 3.8, 1.2, _m("#2a3c46", "metal"), 1.3),
	]

static func _well() -> Array:
	var A := CharacterArt
	var stonem := _m("#8e8880", "cloth")
	var wood := _m("#6a4a30", "wood")
	var thatch := _m("#a8844a", "hair")
	return [
		A.ellipse(0, -8.0, 10.0, 4.5, stonem, 1.0, {"pattern": "rubble"}),
		A.box(-10.0, -8.0, 10.0, -1.0, stonem, 1.05, {"pattern": "rubble"}),
		A.ellipse(0, -1.5, 10.0, 2.0, stonem, 1.04, {"pattern": "rubble"}),
		A.ellipse(0, -8.5, 7.0, 2.6, _m("#111820", "metal"), 1.2),
		A.line(Vector2(-8.0, -7.0), Vector2(-8.0, -25.0), 1.8, wood, 2.0),
		A.line(Vector2(8.0, -7.0), Vector2(8.0, -25.0), 1.8, wood, 2.0),
		A.line(Vector2(-9.0, -23.0), Vector2(9.0, -23.0), 1.6, wood, 2.1),
		A.line(Vector2(0, -23.0), Vector2(0, -14.0), 0.8, _m("#b8a47a"), 2.2, {"flat": true}),
		A.box(-2.0, -15.0, 2.0, -11.0, wood, 2.3, {"pattern": "planks"}),
		A.taper(0, -33.0, 2.0, -23.5, 12.0, thatch, 3.0, {"pattern": "thatch"}),
	]

static func _cart() -> Array:
	var A := CharacterArt
	var wood := _m("#7a5838", "wood")
	var dark := _m("#4e3826", "wood")
	return [
		# A wheel lying flat in the mud, the bed tipped onto its broken axle
		A.ellipse(10.0, -2.0, 6.0, 2.2, dark, 0.5),
		A.ellipse(10.0, -2.0, 3.5, 1.1, _m(MUD, "leather"), 0.6),
		A.line(Vector2(-14.0, -7.0), Vector2(9.0, -12.0), 7.0, wood, 2.0, {"pattern": "hplanks"}),
		A.line(Vector2(-14.0, -10.5), Vector2(9.0, -15.5), 1.6, dark, 2.1),
		A.line(Vector2(9.0, -12.0), Vector2(17.0, -5.0), 1.5, dark, 2.2),
		A.ellipse(-7.0, -5.5, 5.5, 5.5, dark, 3.0),
		A.ellipse(-7.0, -5.5, 3.8, 3.8, _m(MUD, "leather"), 3.1, {"flat": true, "tone": -1}),
		A.line(Vector2(-10.5, -5.5), Vector2(-3.5, -5.5), 1.0, dark, 3.2),
		A.line(Vector2(-7.0, -9.0), Vector2(-7.0, -2.0), 1.0, dark, 3.2),
		A.ellipse(-7.0, -5.5, 1.3, 1.3, wood, 3.3),
	]

static func _grave(seed_value: int) -> Array:
	var A := CharacterArt
	var earth := _m("#5c4632", "leather")
	var wood := _m("#7a6046", "wood")
	var s := [
		A.ellipse(0, -3.0, 6.5, 3.2, earth, 1.0, {"pattern": "weave"}),
		A.line(Vector2(0, -4.0), Vector2(0, -16.0), 1.8, wood, 2.0),
		A.line(Vector2(-3.5, -12.5), Vector2(3.5, -12.5), 1.6, wood, 2.1),
	]
	if seed_value % 3 == 0:
		s.append(A.px(-3, -2, Color("#d8d0b8"), 3.0))
		s.append(A.px(2, -3, Color("#c8584a"), 3.0))
	return s

static func _barricade(seed_value: int) -> Array:
	var A := CharacterArt
	var wood := _m("#6a4c32", "wood")
	var bramble := _m("#3c3a24", "hair")
	var s := [
		A.line(Vector2(-8.0, 0), Vector2(5.0, -15.0), 1.8, wood, 1.0),
		A.line(Vector2(8.0, 0), Vector2(-5.0, -15.0), 1.8, wood, 1.1),
		A.ellipse(-3.0, -5.0, 6.0, 4.0, bramble, 2.0, {"pattern": "leaf"}),
		A.ellipse(4.0, -6.0, 5.0, 4.5, bramble, 2.1, {"pattern": "leaf"}),
		A.ellipse(0, -9.0, 4.0, 3.0, bramble, 2.2, {"pattern": "leaf"}),
	]
	for i in 5:
		var h := CharacterArt._h(seed_value, i)
		s.append(A.px(h % 14 - 7, -2 - (h / 14) % 10, Color("#c8b890"), 3.0))
	return s

static func _fence(horiz: bool, vert: bool, right: bool, up: bool) -> Array:
	var A := CharacterArt
	var wood := _m("#73553a", "wood")
	var s: Array = []
	s.append(A.box(-1.2, -11.0, 1.2, 0, wood, 2.0))
	s.append(A.ellipse(0, -11.0, 1.2, 0.8, wood, 2.05, {"tone": 1}))
	if horiz:
		var x0 := -8.0
		var x1 := 8.0 if right else 0.0
		if not right:
			x0 = -8.0
		s.append(A.box(x0, -9.0, x1, -7.5, wood, 1.9, {"pattern": "planks"}))
		s.append(A.box(x0, -4.5, x1, -3.0, wood, 1.9))
	if vert and up:
		s.append(A.line(Vector2(0, -9.0), Vector2(0, -25.0), 1.6, wood, 1.8))
		s.append(A.line(Vector2(0.5, -4.0), Vector2(0.5, -20.0), 1.4, wood, 1.7, {"tone": -1}))
	return s

static func _pew(run: int) -> Array:
	var A := CharacterArt
	var wood := _m("#6e4a2e", "wood")
	var W := run * TILE - 2.0
	var hw := W / 2.0
	return [
		A.box(-hw, -15.0, hw, -8.0, wood, 1.0, {"pattern": "hplanks", "tone": -1}),
		A.box(-hw, -16.0, hw, -14.5, wood, 1.1, {"tone": 1}),
		A.box(-hw, -8.0, hw, -5.0, wood, 2.0, {"pattern": "hplanks"}),
		A.box(-hw, -5.0, -hw + 2.0, 0, wood, 1.5, {"tone": -1}),
		A.box(hw - 2.0, -5.0, hw, 0, wood, 1.5, {"tone": -1}),
	]

static func _altar(run: int) -> Array:
	var A := CharacterArt
	var stonem := _m("#a69f94", "cloth")
	var linen := _m("#ebe5d6", "cloth")
	var gold := _m("#cfa84e", "metal")
	var wax := _m("#efe6cf", "cloth")
	var W := run * TILE - 4.0
	var hw := W / 2.0
	var s := [
		A.box(-hw, -12.0, hw, 0, stonem, 1.0, {"pattern": "brick"}),
		A.box(-hw - 1.0, -13.5, hw + 1.0, -10.0, linen, 2.0),
		A.box(-6.0, -10.0, 6.0, -3.0, linen, 2.0, {"tone": -1}),
		A.box(-6.0, -4.0, 6.0, -3.0, gold, 2.1, {"flat": true}),
		A.line(Vector2(0, -14.0), Vector2(0, -27.0), 1.6, gold, 3.0),
		A.line(Vector2(-4.0, -23.0), Vector2(4.0, -23.0), 1.6, gold, 3.1),
	]
	for x in [-hw + 4.0, -hw + 9.0, hw - 9.0, hw - 4.0]:
		s.append(A.box(x - 0.8, -19.0, x + 0.8, -13.5, wax, 3.0))
		s.append(A.px(int(floor(x)), -21, Color("#ffd27a"), 3.5))
		s.append(A.px(int(floor(x)), -20, Color("#fff2c0"), 3.5))
		s.append(A.halo(x, -20.5, 4.0, Color(1.0, 0.78, 0.4), 0.45))
	return s

# --- Staithe ---------------------------------------------------------------

static func _parapet(runs_on: bool) -> Array:
	var A := CharacterArt
	var stonem := _m("#8b857d", "cloth")
	if runs_on:
		# Seen from above: only the coping shows
		return [
			A.box(-8.0, -19.0, 8.0, 0, stonem, 1.2, {"flat": true, "tone": 1}),
			A.box(-8.0, -11.0, 8.0, -10.3, stonem, 1.3, {"flat": true, "tone": -1}),
		]
	return [
		A.box(-8.0, -12.0, 8.0, 0, stonem, 1.0, {"flat": true, "pattern": "brick"}),
		A.box(-8.0, -2.0, 8.0, 0, stonem, 1.1, {"flat": true, "tone": -1}),
		A.box(-8.0, -19.0, 8.0, -12.0, stonem, 1.2, {"flat": true, "tone": 1}),
		A.box(-8.0, -12.8, 8.0, -12.0, stonem, 1.3, {"flat": true, "tone": -1}),
	]

static func _town_wall(run: int) -> Array:
	var A := CharacterArt
	var stonem := _m("#8f8880", "cloth")
	var hw := run * TILE / 2.0
	var s := [
		A.box(-hw, -32.0, hw, 0, stonem, 1.0, {"flat": true, "pattern": "brick"}),
		A.box(-hw, -3.0, hw, 0, stonem, 1.1, {"flat": true, "tone": -1, "pattern": "brick"}),
		A.box(-hw, -33.0, hw, -31.0, stonem, 1.2, {"flat": true, "tone": 1}),
		A.box(-hw, -31.0, hw, -29.5, stonem, 1.2, {"flat": true, "tone": -1}),
	]
	for i in run * 2:
		if i % 2 == 0:
			var x := -hw + i * 8.0
			s.append(A.box(x + 1.0, -39.0, x + 8.0, -33.0, stonem, 1.3, {"flat": true}))
			s.append(A.box(x + 1.0, -40.0, x + 8.0, -38.5, stonem, 1.4, {"flat": true, "tone": 1}))
	return s

static func _stall(run: int, seed_value: int) -> Array:
	var A := CharacterArt
	var wood := _m("#73553a", "wood")
	var cloths := ["#a8402e", "#3f6a8c", "#5c7a3c"]
	var stripe := _m(cloths[seed_value % 3], "cloth")
	var linen := _m("#e6dcc2", "cloth")
	var hw := run * TILE / 2.0 - 1.0
	var s := [
		A.box(-hw + 1.0, -26.0, -hw + 2.5, 0, wood, 1.0),
		A.box(hw - 2.5, -26.0, hw - 1.0, 0, wood, 1.0),
		A.box(-hw, -11.0, hw, -8.5, wood, 2.0, {"tone": 1}),
		A.box(-hw + 1.0, -8.5, hw - 1.0, -1.0, wood, 1.9, {"pattern": "planks", "tone": -1}),
	]
	var goods := [["#c98a44", "#d9a860"], ["#8aa04a", "#b8453a"], ["#c9b48a", "#7c5634"]]
	var g: Array = goods[(seed_value / 3) % 3]
	var n := int(hw * 2.0 / 5.0)
	for i in n:
		var x := -hw + 3.5 + i * 5.0
		s.append(A.ellipse(x, -12.5, 2.3, 1.9, _m(g[i % 2], "cloth"), 2.2 + i * 0.01))
	var bands := int(hw / 2.0)
	for i in bands:
		var x := -hw - 2.0 + i * (hw * 2.0 + 4.0) / bands
		var w := (hw * 2.0 + 4.0) / bands
		s.append(A.box(x, -32.0, x + w, -23.0, stripe if i % 2 == 0 else linen, 3.0, {"flat": true}))
		s.append(A.ellipse(x + w / 2.0, -23.0, w / 2.0, 2.0, stripe if i % 2 == 0 else linen, 3.0, {"tone": -1}))
	s.append(A.box(-hw - 2.0, -33.0, hw + 2.0, -31.5, linen, 3.2))
	return s

static func _wagon(run: int) -> Array:
	var A := CharacterArt
	var wood := _m("#7a5838", "wood")
	var dark := _m("#4e3826", "wood")
	var canvas := _m("#d8ceb4", "cloth")
	var hw := run * TILE / 2.0
	var s := [
		A.box(-hw + 1.0, -14.0, hw - 1.0, -6.0, wood, 2.0, {"pattern": "hplanks"}),
		A.ellipse(0, -19.0, hw - 2.0, 11.0, canvas, 1.5, {"clip": [-99, -99, 99, -13.0]}),
		A.box(-hw + 2.0, -18.0, hw - 2.0, -13.0, canvas, 1.5),
	]
	for x in [-hw * 0.45, 0.0, hw * 0.45]:
		s.append(A.line(Vector2(x, -14.0), Vector2(x * 0.9, -28.5), 0.8, canvas, 1.6, {"tone": -1, "flat": true}))
	for x in [-hw + 6.0, hw - 6.0]:
		s.append(A.ellipse(x, -5.0, 5.0, 5.0, dark, 3.0))
		s.append(A.ellipse(x, -5.0, 3.4, 3.4, _m(MUD, "leather"), 3.1, {"flat": true, "tone": -1}))
		s.append(A.line(Vector2(x - 3.5, -5.0), Vector2(x + 3.5, -5.0), 1.0, dark, 3.2))
		s.append(A.line(Vector2(x, -8.5), Vector2(x, -1.5), 1.0, dark, 3.2))
	return s

static func _boat(run: int) -> Array:
	var A := CharacterArt
	var hull := _m("#5f5244", "wood")
	var hw := run * TILE / 2.0 - 1.0
	return [
		A.ellipse(0, -3.0, hw, 10.0, hull, 1.0, {"clip": [-99, -99, 99, 0], "pattern": "hplanks"}),
		A.line(Vector2(-hw + 5.0, -11.0), Vector2(hw - 5.0, -11.0), 1.6, hull, 1.2, {"tone": 1}),
		A.ellipse(-hw * 0.5, 0, 3.0, 1.8, _m(GRASS, "hair"), 2.0),
		A.ellipse(hw * 0.4, 0, 4.0, 2.2, _m(GRASS, "hair"), 2.0),
	]

static func _lantern() -> Array:
	var A := CharacterArt
	var iron := _m("#3c3c46", "metal")
	var stonem := _m("#8b857d", "cloth")
	return [
		A.box(-5.0, -5.0, 5.0, 0, stonem, 1.0, {"pattern": "brick"}),
		A.box(-1.2, -30.0, 1.2, -4.0, iron, 1.5),
		A.box(-4.5, -41.0, 4.5, -30.0, _m("#ffd57a", "glow"), 2.0),
		A.ellipse(0, -35.5, 2.2, 3.6, _m("#fff6d0", "glow"), 2.2),
		A.box(-5.0, -31.0, 5.0, -29.5, iron, 2.3),
		A.box(-5.0, -42.0, 5.0, -40.5, iron, 2.3),
		A.box(-5.0, -41.0, -4.0, -30.0, iron, 2.3),
		A.box(4.0, -41.0, 5.0, -30.0, iron, 2.3),
		A.taper(0, -47.0, 0.6, -42.0, 5.0, iron, 2.4),
		A.halo(0, -35.5, 17.0, Color(1.0, 0.8, 0.4), 0.6),
	]

static func _crates(seed_value: int) -> Array:
	var A := CharacterArt
	var wood := _m("#80603e", "wood")
	var sack := _m("#b8a074", "cloth")
	if seed_value % 2 == 0:
		return [
			A.box(-8.0, -11.0, 3.0, 0, wood, 1.0, {"pattern": "planks"}),
			A.box(-8.0, -12.0, 3.0, -10.5, wood, 1.1, {"tone": 1}),
			A.box(-5.0, -20.0, 5.0, -11.0, wood, 1.2, {"pattern": "hplanks"}),
			A.ellipse(5.0, -4.5, 4.5, 5.0, sack, 2.0, {"pattern": "weave"}),
		]
	return [
		A.ellipse(-3.5, -5.0, 5.0, 5.5, sack, 1.0, {"pattern": "weave"}),
		A.ellipse(4.0, -4.5, 4.8, 5.0, sack, 1.2, {"pattern": "weave"}),
		A.ellipse(0, -11.5, 4.8, 5.0, sack, 1.4, {"pattern": "weave"}),
		A.ellipse(0, -16.5, 1.6, 1.4, sack, 1.5, {"tone": -1}),
	]

static func _open_grave(seed_value: int) -> Array:
	var A := CharacterArt
	var earth := _m("#5c4632", "leather")
	var s := [
		A.ellipse(5.5, -7.0, 4.0, 6.0, earth, 1.0, {"pattern": "weave"}),
		A.box(-7.0, -15.0, 2.5, -1.0, earth, 1.2, {"flat": true}),
		A.box(-6.0, -14.0, 1.5, -1.5, _m("#1c1512", "cloth"), 1.3, {"flat": true}),
		A.box(-6.0, -14.0, 1.5, -11.5, _m("#1c1512", "cloth"), 1.4, {"flat": true, "tone": -1}),
	]
	if seed_value % 4 == 0:
		s.append(A.box(-6.0, -5.0, 1.5, -1.5, _m("#3e5866", "metal"), 1.5, {"flat": true}))   # rainwater
	return s

static func _milestone() -> Array:
	var A := CharacterArt
	var stonem := _m("#979088", "cloth")
	return [
		A.box(-4.5, -13.0, 4.5, 0, stonem, 1.0),
		A.ellipse(0, -13.0, 4.5, 4.0, stonem, 1.0),
		A.box(-2.5, -12.0, 2.5, -11.0, stonem, 1.2, {"flat": true, "tone": -2}),
		A.box(-2.0, -9.5, 2.0, -8.5, stonem, 1.2, {"flat": true, "tone": -2}),
		A.ellipse(-4.0, 0, 2.5, 1.6, _m(GRASS, "hair"), 2.0),
	]

static func _table(run: int) -> Array:
	var A := CharacterArt
	var wood := _m("#7a5638", "wood")
	var hw := run * TILE / 2.0 - 1.0
	return [
		A.box(-hw + 1.0, -8.0, -hw + 3.0, 0, wood, 1.0, {"tone": -1}),
		A.box(hw - 3.0, -8.0, hw - 1.0, 0, wood, 1.0, {"tone": -1}),
		A.box(-hw, -15.0, hw, -8.0, wood, 2.0, {"flat": true, "pattern": "hplanks"}),
		A.box(-hw, -8.5, hw, -7.0, wood, 2.1, {"tone": -1}),
		A.box(-7.0, -15.0, 3.0, -10.0, _m("#ece2c8", "cloth"), 2.2),
		A.box(-2.3, -15.0, -1.7, -10.0, _m("#8a5a3a", "cloth"), 2.3, {"flat": true}),
		A.box(6.5, -18.0, 8.0, -12.0, _m("#efe6cf", "cloth"), 2.4),
		A.px(7, -20, Color("#ffd27a"), 3.5),
		A.halo(7.2, -19.5, 5.0, Color(1.0, 0.78, 0.4), 0.45),
	]

static func _hearth(run: int) -> Array:
	var A := CharacterArt
	var stonem := _m("#7f7870", "cloth")
	var hw := run * TILE / 2.0
	return [
		A.box(-hw, -26.0, hw, 0, stonem, 1.0, {"flat": true, "pattern": "rubble"}),
		A.box(-hw - 1.0, -28.0, hw + 1.0, -24.5, _m("#5c4232", "wood"), 1.5),
		A.box(-hw + 5.0, -17.0, hw - 5.0, 0, _m("#1a1210", "cloth"), 1.2, {"flat": true}),
		A.line(Vector2(-6.0, -1.5), Vector2(6.0, -2.5), 2.4, _m("#4a3224", "wood"), 2.0),
		A.ellipse(-2.5, -5.0, 3.0, 4.0, _m("#e8642a", "glow"), 2.2),
		A.ellipse(2.5, -5.5, 3.0, 4.5, _m("#f08a34", "glow"), 2.3),
		A.ellipse(0, -4.5, 2.4, 3.2, _m("#ffe08a", "glow"), 2.4),
		A.halo(0, -6.0, 15.0, Color(1.0, 0.6, 0.25), 0.5),
	]
