class_name CharacterArt
extends RefCounted

## Character sprite sheets, drawn in code at native pixel size.
##
## Each character is described as simple shapes (ellipses, tapered boxes, thick
## lines, single pixels) with a material and a depth. The renderer lights them from
## the upper left, picks one of five hand-tuned tones per material (cool, purple-ish
## shadows; warm highlights), darkens pixels that sit just under an overlapping
## shape, and adds a colored outline. The shapes themselves live in CharacterDesigns.
##
## A sheet has 6 columns and 3 rows:
##   columns: 0-1 idle (breathing), 2-5 walk cycle
##   rows:    0 facing down, 1 facing up, 2 facing right (flip for left)
## The figure's feet sit on the frame's bottom center, FEET_GAP pixels above the edge.

const COLS := 6
const ROWS := 3
const FEET_GAP := 2

const ROW_DOWN := 0
const ROW_UP := 1
const ROW_SIDE := 2

## Light from the upper left, slightly in front
const LIGHT := Vector3(-0.485, -0.573, 0.661)
const OUTLINE := Color(0.07, 0.05, 0.09)

static var _cache: Dictionary = {}
static var _ramps: Dictionary = {}

static func has_kind(kind: String) -> bool:
	return CharacterDesigns.KINDS.has(kind)

static func frame_size(kind: String) -> Vector2i:
	return CharacterDesigns.frame_size(kind)

## Distance from the top of a frame to the figure's feet
static func feet_y(kind: String) -> int:
	return frame_size(kind).y - FEET_GAP

## How tall the figure itself stands, from its feet to the top of its head
static func height(kind: String) -> int:
	var frame := get_sheet(kind).get_image().get_region(Rect2i(Vector2i.ZERO, frame_size(kind)))
	return feet_y(kind) - frame.get_used_rect().position.y

static func get_sheet(kind: String) -> Texture2D:
	if _cache.has(kind):
		return _cache[kind]
	var tex := ImageTexture.create_from_image(build_sheet_image(kind))
	_cache[kind] = tex
	return tex

static func build_sheet_image(kind: String) -> Image:
	var fs := frame_size(kind)
	var sheet := Image.create(fs.x * COLS, fs.y * ROWS, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0, 0, 0, 0))
	for row in ROWS:
		for col in COLS:
			var shapes: Array = CharacterDesigns.build(kind, row, pose(col))
			var img := render(shapes, fs)
			sheet.blit_rect(img, Rect2i(Vector2i.ZERO, fs), Vector2i(col * fs.x, row * fs.y))
	return sheet

## One frame of a party member in the given gear look (see CharacterDesigns.build_dressed)
static func dressed_frame(kind: String, look: Dictionary, row: int = ROW_DOWN, col: int = 0) -> Image:
	return render(CharacterDesigns.build_dressed(kind, look, row, pose(col)), frame_size(kind))

## Body offsets for each column of the sheet
static func pose(col: int) -> Dictionary:
	match col:
		1: return {"bob": 0, "breathe": 1, "stride": 0, "lift": 0, "frame": 1}
		2: return {"bob": 0, "breathe": 0, "stride": 2, "lift": -1, "frame": 2}
		3: return {"bob": -1, "breathe": 0, "stride": 0, "lift": 0, "frame": 3}
		4: return {"bob": 0, "breathe": 0, "stride": -2, "lift": 1, "frame": 4}
		5: return {"bob": -1, "breathe": 0, "stride": 0, "lift": 0, "frame": 5}
	return {"bob": 0, "breathe": 0, "stride": 0, "lift": 0, "frame": 0}

# --- Materials -------------------------------------------------------------

## A material: a five-tone ramp built from one base color.
## kind: cloth, skin, hair, metal, wood, leather, glow
static func mat(color: Color, kind: String = "cloth") -> Dictionary:
	var key := "%s|%s" % [color.to_html(), kind]
	if not _ramps.has(key):
		_ramps[key] = {"ramp": _ramp(color, kind), "kind": kind, "max": _max_tone(kind)}
	return _ramps[key]

static func _max_tone(kind: String) -> int:
	match kind:
		"metal", "hair", "glow", "leather":
			return 4
	return 3

static func _ramp(c: Color, kind: String) -> PackedColorArray:
	var vm := [0.45, 0.68, 1.0, 1.2, 1.4]
	var sm := [0.1, 0.06, 0.0, -0.06, -0.14]
	var shift := [0.1, 0.05, 0.0, 0.04, 0.08]
	match kind:
		"skin":
			vm = [0.62, 0.8, 1.0, 1.1, 1.18]
			sm = [0.1, 0.05, 0.0, -0.04, -0.08]
		"metal":
			vm = [0.4, 0.66, 1.0, 1.32, 1.7]
			sm = [0.06, 0.03, 0.0, -0.05, -0.2]
			shift = [0.14, 0.08, 0.0, 0.0, 0.0]
		"glow":
			vm = [0.85, 0.95, 1.0, 1.1, 1.2]
			sm = [0.0, 0.0, 0.0, -0.15, -0.35]
	var out := PackedColorArray()
	for i in 5:
		var h := c.h
		if i < 2:
			h = _hue_toward(h, 0.70, shift[i])   # shadows lean cool, toward violet
		elif i > 2:
			h = _hue_toward(h, 0.12, shift[i])   # highlights lean warm, toward gold
		var s: float = clamp(c.s + sm[i], 0.0, 1.0)
		var v: float = clamp(c.v * vm[i] + (i - 2) * 0.025, 0.0, 1.0)
		out.append(Color.from_hsv(h, s, v))
	return out

static func _hue_toward(h: float, target: float, amount: float) -> float:
	var diff := wrapf(target - h, -0.5, 0.5)
	return wrapf(h + diff * amount, 0.0, 1.0)

# --- Shapes ----------------------------------------------------------------
## All coordinates are in pixels relative to the feet (y is negative upward).
## Every shape takes a material, a depth (z) and an optional options dictionary:
##   clip: [x0, y0, x1, y1]   only draw inside this box
##   tone: int                 shift every tone up or down (e.g. -1 for the far arm)
##   pattern: "mail"           chainmail checker
##   ragged: int               a seed: nibble the bottom edge away
##   flat: true                no shading, base tone only

static func ellipse(cx: float, cy: float, rx: float, ry: float, m: Dictionary, z: float, o: Dictionary = {}) -> Dictionary:
	return _shape(o, {"t": "e", "cx": cx, "cy": cy, "rx": rx, "ry": ry, "m": m, "z": z,
		"bb": Rect2(cx - rx, cy - ry, rx * 2, ry * 2)})

static func box(x0: float, y0: float, x1: float, y1: float, m: Dictionary, z: float, o: Dictionary = {}) -> Dictionary:
	return _shape(o, {"t": "r", "x0": x0, "y0": y0, "x1": x1, "y1": y1, "m": m, "z": z,
		"bb": Rect2(x0, y0, x1 - x0, y1 - y0)})

## A box that is `top` half-wide at y0 and `bottom` half-wide at y1
static func taper(cx: float, y0: float, top: float, y1: float, bottom: float, m: Dictionary, z: float, o: Dictionary = {}) -> Dictionary:
	var w: float = max(top, bottom)
	return _shape(o, {"t": "p", "cx": cx, "y0": y0, "a": top, "y1": y1, "b": bottom, "m": m, "z": z,
		"bb": Rect2(cx - w, y0, w * 2, y1 - y0)})

## A thick line from a to b
static func line(a: Vector2, b: Vector2, width: float, m: Dictionary, z: float, o: Dictionary = {}) -> Dictionary:
	var r := width / 2.0
	var bb := Rect2(a, Vector2.ZERO).expand(b).grow(r)
	return _shape(o, {"t": "l", "a": a, "b": b, "w": width, "m": m, "z": z, "bb": bb})

## One exact pixel of an exact color (eyes, buckles, sparkles)
static func px(x: int, y: int, color: Color, z: float = 20.0) -> Dictionary:
	return {"t": "x", "x": x, "y": y, "c": color, "z": z, "bb": Rect2(x, y, 1, 1), "no_cast": true}

## A soft additive glow, drawn after the outline
static func halo(cx: float, cy: float, r: float, color: Color, strength: float = 0.45) -> Dictionary:
	return {"t": "h", "cx": cx, "cy": cy, "r": r, "c": color, "s": strength, "z": 99.0, "bb": Rect2(cx - r, cy - r, r * 2, r * 2)}

static func _shape(o: Dictionary, s: Dictionary) -> Dictionary:
	s.merge(o, true)
	return s

# --- Rendering -------------------------------------------------------------

static func render(shapes: Array, fs: Vector2i) -> Image:
	var origin := Vector2(fs.x / 2.0, fs.y - FEET_GAP)
	var n := fs.x * fs.y
	var zbuf := PackedFloat32Array()
	zbuf.resize(n)
	zbuf.fill(-1.0e9)
	var tones := PackedInt32Array()
	tones.resize(n)
	tones.fill(-1)
	var owner: Array = []
	owner.resize(n)
	var halos: Array = []

	# Stable sort by depth, so equal depths keep their written order
	var order: Array = []
	for i in shapes.size():
		order.append([shapes[i].z, i])
	order.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))

	for entry in order:
		var s: Dictionary = shapes[entry[1]]
		if s.t == "h":
			halos.append(s)
			continue
		var bb: Rect2 = s.bb
		var x_from := int(floor(bb.position.x + origin.x)) - 1
		var x_to := int(ceil(bb.end.x + origin.x)) + 1
		var y_from := int(floor(bb.position.y + origin.y)) - 1
		var y_to := int(ceil(bb.end.y + origin.y)) + 1
		for py in range(max(y_from, 0), min(y_to, fs.y)):
			for pxl in range(max(x_from, 0), min(x_to, fs.x)):
				var p := Vector2(pxl + 0.5 - origin.x, py + 0.5 - origin.y)
				if s.has("clip"):
					var c: Array = s.clip
					if p.x < c[0] or p.y < c[1] or p.x > c[2] or p.y > c[3]:
						continue
				var nrm := _hit(s, p)
				if nrm == Vector3.ZERO:
					continue
				if s.has("ragged") and _nibbled(s, p, pxl):
					continue
				var idx := py * fs.x + pxl
				if s.z < zbuf[idx]:
					continue
				zbuf[idx] = s.z
				owner[idx] = s
				tones[idx] = _tone(s, nrm, pxl, py)

	# Pixels just below or beside a shape drawn on top of them sit in its shadow
	var shaded := tones.duplicate()
	for y in fs.y:
		for x in fs.x:
			var idx := y * fs.x + x
			if tones[idx] < 0 or owner[idx].t == "x":
				continue
			for d in [Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx < 0 or ny < 0 or nx >= fs.x or ny >= fs.y:
					continue
				var j := ny * fs.x + nx
				if tones[j] < 0 or owner[j] == owner[idx] or owner[j].get("no_cast", false):
					continue
				if zbuf[j] > zbuf[idx] + 0.5:
					shaded[idx] = max(0, tones[idx] - 1)
					break

	var img := Image.create(fs.x, fs.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in fs.y:
		for x in fs.x:
			var idx := y * fs.x + x
			if tones[idx] < 0:
				continue
			var s: Dictionary = owner[idx]
			if s.t == "x":
				img.set_pixel(x, y, s.c)
			else:
				img.set_pixel(x, y, s.m.ramp[shaded[idx]])

	_outline(img, owner, fs)
	for h in halos:
		_draw_halo(img, h, origin, fs)
	return img

## The surface direction at p, or Vector3.ZERO when p is outside the shape
static func _hit(s: Dictionary, p: Vector2) -> Vector3:
	match s.t:
		"e":
			var dx: float = (p.x - s.cx) / s.rx
			var dy: float = (p.y - s.cy) / s.ry
			var d2 := dx * dx + dy * dy
			if d2 > 1.0:
				return Vector3.ZERO
			return Vector3(dx * 0.9, dy * 0.9, sqrt(max(0.05, 1.0 - d2 * 0.81))).normalized()
		"r":
			if p.x < s.x0 or p.x > s.x1 or p.y < s.y0 or p.y > s.y1:
				return Vector3.ZERO
			if s.get("flat", false):
				return Vector3(0, 0, 1)
			var hw: float = max(0.5, (s.x1 - s.x0) / 2.0)
			var u: float = clamp((p.x - (s.x0 + s.x1) / 2.0) / hw, -1.0, 1.0)
			var v: float = clamp((p.y - (s.y0 + s.y1) / 2.0) / max(0.5, (s.y1 - s.y0) / 2.0), -1.0, 1.0)
			return _cyl(u, v)
		"p":
			if p.y < s.y0 or p.y > s.y1:
				return Vector3.ZERO
			var t: float = (p.y - s.y0) / max(0.01, s.y1 - s.y0)
			var hw: float = lerp(float(s.a), float(s.b), t)
			if abs(p.x - s.cx) > hw:
				return Vector3.ZERO
			if s.get("flat", false):
				return Vector3(0, 0, 1)
			return _cyl(clamp((p.x - s.cx) / max(0.5, hw), -1.0, 1.0), t * 2.0 - 1.0)
		"l":
			var a: Vector2 = s.a
			var b: Vector2 = s.b
			var ab := b - a
			var t: float = clamp((p - a).dot(ab) / max(0.001, ab.length_squared()), 0.0, 1.0)
			var closest := a + ab * t
			var off := p - closest
			var r: float = s.w / 2.0
			if off.length() > r:
				return Vector3.ZERO
			var perp := Vector2(-ab.y, ab.x).normalized()
			if perp.x > 0 or (perp.x == 0 and perp.y > 0):
				perp = -perp
			var u: float = clamp(off.dot(perp) / max(0.5, r), -1.0, 1.0)
			# u > 0 is the side facing the light
			return Vector3(perp.x * u * 0.85, perp.y * u * 0.85 - 0.1, sqrt(max(0.05, 1.0 - u * u * 0.72))).normalized()
		"x":
			if int(floor(p.x)) == s.x and int(floor(p.y)) == s.y:
				return Vector3(0, 0, 1)
			return Vector3.ZERO
	return Vector3.ZERO

## Surface of an upright cylinder; u runs left to right, v top to bottom
static func _cyl(u: float, v: float) -> Vector3:
	return Vector3(u * 0.85, -0.15 + v * 0.2, sqrt(max(0.05, 1.0 - u * u * 0.72))).normalized()

static func _tone(s: Dictionary, nrm: Vector3, x: int, y: int) -> int:
	if s.t == "x":
		return 2
	var d := nrm.dot(LIGHT)
	var t := 2
	if s.get("flat", false):
		t = 2
	elif d < 0.0:
		t = 0
	elif d < 0.4:
		t = 1
	elif d < 0.8:
		t = 2
	elif d < 0.94:
		t = 3
	else:
		t = 4
	t += int(s.get("tone", 0))
	t += _pattern(s.get("pattern", ""), x, y)
	return clamp(t, 0, s.m.max)

## Surface texture: a tone offset for the pixel at (x, y) of the frame
static func _pattern(p: String, x: int, y: int) -> int:
	match p:
		"":
			return 0
		"mail":
			return -1 if (x + y * 2) % 4 == 0 else 0
		"weave":
			return -1 if (x + y) % 3 == 0 else 0
		"leaf":
			# Clumps of leaves: 2x2 cells, some sunlit, some in shadow
			var h := _h(x >> 1, y >> 1) % 9
			if h == 0 or h == 1:
				return -1
			if h == 2:
				return 1
			return 0
		"bark":
			return -1 if x % 2 == 0 and _h(x, y / 3) % 3 != 0 else 0
		"thatch":
			# Bundled straw in courses, with loose strands
			if y % 4 == 0:
				return -1
			if _h(x, y / 4) % 5 == 0:
				return -1
			if _h(x + 7, y) % 11 == 0:
				return 1
			return 0
		"slate":
			if y % 4 == 0:
				return -1
			if (x + (y / 4 % 2) * 3) % 6 == 0:
				return -1
			return 0
		"brick":
			if y % 4 == 0:
				return -1
			if (x + (y / 4 % 2) * 4) % 8 == 0:
				return -1
			if _h(x / 8, y / 4) % 4 == 0:
				return 1 if (x + y) % 5 == 0 else 0
			return 0
		"rubble":
			# Uneven fieldstone
			var cell := _h((x + (y / 5 % 2) * 3) / 6, y / 5)
			if y % 5 == 0 or (x + (y / 5 % 2) * 3) % 6 == 0:
				return -1
			return 1 if cell % 4 == 0 else 0
		"planks":
			if x % 4 == 0:
				return -1
			return 1 if _h(x / 4, y / 6) % 5 == 0 and y % 6 == 2 else 0
		"hplanks":
			if y % 3 == 0:
				return -1
			return 0
	return 0

static func _h(a: int, b: int) -> int:
	return abs(hash(Vector2i(a, b)))

static func _nibbled(s: Dictionary, p: Vector2, x: int) -> bool:
	var bottom: float = s.bb.end.y
	if p.y < bottom - 2.0:
		return false
	var h := hash(x * 31 + int(s.ragged))
	var depth := h % 3
	return p.y > bottom - depth

## A one-pixel outline in a darkened version of whatever it touches
static func _outline(img: Image, owner: Array, fs: Vector2i) -> void:
	var add: Dictionary = {}
	for y in fs.y:
		for x in fs.x:
			if img.get_pixel(x, y).a > 0.0:
				continue
			var darkest: Color = Color(1, 1, 1)
			var found := false
			for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx < 0 or ny < 0 or nx >= fs.x or ny >= fs.y:
					continue
				var s = owner[ny * fs.x + nx]
				if s == null:
					continue
				var base: Color = s.c if s.t == "x" else s.m.ramp[0]
				var c := base.lerp(OUTLINE, 0.62)
				if not found or c.v < darkest.v:
					darkest = c
				found = true
			if found:
				add[Vector2i(x, y)] = darkest
	for k in add:
		img.set_pixelv(k, add[k])

static func _draw_halo(img: Image, h: Dictionary, origin: Vector2, fs: Vector2i) -> void:
	var cx: float = h.cx + origin.x
	var cy: float = h.cy + origin.y
	var r: float = h.r
	for y in range(max(0, int(cy - r) - 1), min(fs.y, int(cy + r) + 2)):
		for x in range(max(0, int(cx - r) - 1), min(fs.x, int(cx + r) + 2)):
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cy).length()
			if d > r:
				continue
			var a: float = pow(1.0 - d / r, 1.6) * h.s
			var under := img.get_pixel(x, y)
			var glow: Color = h.c
			if under.a <= 0.0:
				img.set_pixel(x, y, Color(glow.r, glow.g, glow.b, a))
			else:
				var mixed := Color(
					min(1.0, under.r + glow.r * a),
					min(1.0, under.g + glow.g * a),
					min(1.0, under.b + glow.b * a), under.a)
				img.set_pixel(x, y, mixed)
