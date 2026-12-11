class_name TitleArt
extends RefCounted

## The title screen painting, drawn in code at 320x180 and shown at 4x so it matches
## the game's pixel art. A wet evening on the moor in the plague year: a low lid of cloud
## with a thin cold break at the horizon, peat-dark hills with mist lying between them,
## a hamlet in the fold of the hills with one thread of smoke, and on the far ridge the
## broken tower of Hallowmere with an ember still in its window. On the near ridge: a
## hawthorn bent by the wind, a stone wayside cross, a horse, Aldric and Elara.
## Nothing in it is warm except the embers.
## The animated parts (rain, embers, crows, fog, the window's flicker) are drawn over it by
## the title screen; window() and ridge_y() say where things are.

const W := 320
const H := 180
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

## Overcast: dark slate overhead, paling to a cold grey-green break at the horizon
const SKY := ["#0a0c0e", "#0f1215", "#14181b", "#1a1f22", "#21272a", "#2a3132", "#363d3c", "#474e4a", "#5d625a", "#777867"]
const SILHOUETTE := Color("#090b0b")
const RIM := Color("#3e4846")       # cold light from the sky, along the tops of things
const CROSS := Vector2i(150, 0)     # x of the wayside cross

static func build() -> Image:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1349
	_sky(img)
	_clouds(img)
	_hills(img, 7, 112.0, 10.0, 0.018, Color("#232a28"), Color("#2e3532"))
	_abbey(img)
	_mist(img, 114, 14, Color("#8a9290"), 0.22)
	_hills(img, 21, 132.0, 7.0, 0.03, Color("#171c1a"), Color("#1f2522"))
	_hamlet(img)
	_mist(img, 134, 10, Color("#6e7775"), 0.2)
	_hills(img, 33, 147.0, 4.0, 0.045, Color("#101413"), Color("#151a18"))
	_near_ridge(img, rng)
	_cross(img)
	_hawthorn(img, rng)
	_figure(img, "horse", 66, ridge_y(66) + 1, 0)
	_figure(img, "knight", 92, ridge_y(92) + 1, 0)
	_figure(img, "cleric", 106, ridge_y(106) + 1, 1)
	return img

static func _threshold(x: int, y: int) -> float:
	return (BAYER[(y % 4) * 4 + (x % 4)] + 0.5) / 16.0

static func _blend(img: Image, x: int, y: int, c: Color, a: float) -> void:
	if x < 0 or y < 0 or x >= W or y >= H:
		return
	img.set_pixel(x, y, img.get_pixel(x, y).lerp(c, clampf(a, 0.0, 1.0)))

static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < W and y < H:
		img.set_pixel(x, y, c)

## Ordered-dithered vertical gradient through the SKY bands, palest just above the hills
static func _sky(img: Image) -> void:
	for y in H:
		var t := clampf(y / 122.0, 0.0, 1.0)
		t = pow(t, 2.2) * (SKY.size() - 1)
		for x in W:
			var tt := clampf(t, 0.0, SKY.size() - 1.001)
			var band := int(tt)
			var c: String = SKY[band + 1] if (tt - band) > _threshold(x, y) else SKY[band]
			img.set_pixel(x, y, Color(c))

## Heavy, ragged cloud: dark bellies, paler where the last light catches their undersides
static func _clouds(img: Image) -> void:
	var n := FastNoiseLite.new()
	n.seed = 1666
	n.frequency = 0.02
	n.fractal_octaves = 4
	for y in 100:
		for x in W:
			var v := n.get_noise_2d(x * 0.55, y * 1.6)
			var fade := 1.0 - y / 100.0
			if v > 0.05:
				# Body of the cloud: darker than the sky behind it
				var a := clampf((v - 0.05) * 3.0, 0.0, 1.0) * (0.35 + fade * 0.5)
				if a > _threshold(x, y) * 0.9:
					_blend(img, x, y, Color("#0c0e10"), 0.55)
				# Underside, a pixel or two below where the cloud thins
				var below := n.get_noise_2d(x * 0.55, (y + 2) * 1.6)
				if below < 0.08 and v < 0.2 and (1.0 - fade) * 0.8 > _threshold(x, y):
					_blend(img, x, y, Color("#5a605c"), 0.3)
	# Where the moon is behind the cloud: a dim, sickly patch
	for y in range(0, 60):
		for x in range(230, 320):
			var d := Vector2(x - 282, (y - 26) * 1.4).length()
			if d < 30 and (1.0 - d / 30.0) * 0.6 > _threshold(x, y):
				_blend(img, x, y, Color("#6f7670"), 0.25)

static func _ridge_noise(noise_seed: int, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = noise_seed
	n.frequency = freq
	n.fractal_octaves = 3
	return n

static func _hills(img: Image, noise_seed: int, base: float, amp: float, freq: float, fill: Color, edge: Color) -> void:
	var n := _ridge_noise(noise_seed, freq)
	for x in W:
		var top := int(base + n.get_noise_1d(x) * amp * 2.0)
		for y in range(max(0, top), H):
			# Heather and peat: a little texture in the ground
			var c := edge if y == top else fill
			if y > top + 1 and (x * 13 + y * 7) % 23 == 0:
				c = fill.darkened(0.25)
			img.set_pixel(x, y, c)

## The far ridge's height at x (where the abbey stands)
static func _far_top(x: int) -> int:
	return int(112.0 + _ridge_noise(7, 0.018).get_noise_1d(x) * 20.0)

## Where the ember glows in Hallowmere's tower, in painting pixels
static func window() -> Vector2i:
	return Vector2i(247, _far_top(250) - 22)

## Hallowmere: a long roof, a broken tower, a lancet window with an ember in it
static func _abbey(img: Image) -> void:
	var col := Color("#161b1b")
	var ground := _far_top(250)
	for x in range(222, 262):
		for y in range(ground - 9, ground + 2):
			img.set_pixel(x, y, col)
	for i in 20:
		for x in range(222 + i, 262 - i):
			if x < 252 or i < 4:
				img.set_pixel(x, ground - 10 - i / 2, col)
	for x in range(242, 252):
		var top: int = ground - 34 + [0, 2, 1, 4, 6, 3, 7, 9, 8, 12][x - 242]
		for y in range(top, ground):
			img.set_pixel(x, y, col)
	for x in [224, 232, 240]:
		for y in range(ground - 12, ground):
			img.set_pixel(x, y, col)
	# Cold light along the roof line
	for x in range(222, 252):
		_blend(img, x, ground - 10 - mini(x - 222, 261 - x) / 2, RIM, 0.35)
	var w := window()
	for y in range(w.y - 3, w.y + 3):
		img.set_pixel(w.x, y, Color("#ff9a3a"))
		img.set_pixel(w.x + 1, y, Color("#e0602a"))
	img.set_pixel(w.x, w.y - 4, Color("#c04a20"))

## A few roofs in the fold of the hills, one chimney still smoking
static func _hamlet(img: Image) -> void:
	var col := Color("#121614")
	for h in [[176, 7, 5], [185, 6, 4], [193, 8, 5], [204, 5, 3]]:
		var x0: int = h[0]
		var w: int = h[1]
		var tall: int = h[2]
		var base := int(132.0 + _ridge_noise(21, 0.03).get_noise_1d(x0) * 14.0) + 2
		for i in w:
			for y in range(base - tall + abs(i - w / 2) / 2, base + 1):
				_put(img, x0 + i, y, col)
	# Smoke, leaning with the wind, thinning as it climbs
	var sx := 196.0
	for y in range(80, 126):
		sx += 0.35
		var a := (y - 80) / 46.0
		for dx in range(-1, 2):
			if a * 0.7 > _threshold(int(sx) + dx, y):
				_blend(img, int(sx) + dx, y, Color("#7c8380"), 0.22)

static func _mist(img: Image, y0: int, h: int, c: Color, strength: float) -> void:
	for y in range(y0, y0 + h):
		var t: float = 1.0 - abs((y - y0) - h / 2.0) / (h / 2.0)
		for x in W:
			var wave := 0.5 + 0.5 * sin(x * 0.045 + y * 0.3)
			if t * wave > _threshold(x, y) * 1.2:
				_blend(img, x, y, c, strength)

## The near ridge: high on the left where they stand, falling away to the right
static func ridge_y(x: int) -> int:
	var t := x / float(W)
	return int(140.0 + t * t * 26.0 + sin(x * 0.07) * 1.5)

static func _near_ridge(img: Image, rng: RandomNumberGenerator) -> void:
	for x in W:
		var top := ridge_y(x)
		for y in range(top, H):
			img.set_pixel(x, y, SILHOUETTE)
		_blend(img, x, top, RIM, 0.5)
		# Rushes and heather against the sky
		if rng.randf() < 0.35:
			var tall := rng.randi_range(1, 3)
			for k in tall:
				_put(img, x, top - 1 - k, SILHOUETTE)
			_blend(img, x, top - tall, RIM, 0.25)

## A moorland cross: a stepped base, a weathered shaft, stubby arms
static func _cross(img: Image) -> void:
	var cx := CROSS.x
	var ground := ridge_y(cx)
	var stone := Color("#252b2a")
	var lit := Color("#4a5452")
	for y in range(ground - 3, ground + 1):
		for x in range(cx - 4, cx + 5):
			_put(img, x, y, stone)
	for y in range(ground - 5, ground - 3):
		for x in range(cx - 3, cx + 4):
			_put(img, x, y, stone)
	for y in range(ground - 26, ground - 5):
		for x in range(cx - 1, cx + 2):
			_put(img, x, y, stone)
	for y in range(ground - 22, ground - 19):
		for x in range(cx - 5, cx + 6):
			_put(img, x, y, stone)
	# Light from above on the tops, lichen on the face
	for x in range(cx - 5, cx + 6):
		_put(img, x, ground - 22, lit)
	for x in range(cx - 1, cx + 2):
		_put(img, x, ground - 26, lit)
	_put(img, cx - 3, ground - 5, lit)
	_put(img, cx + 3, ground - 5, lit)
	for p in [Vector2i(cx, ground - 14), Vector2i(cx - 1, ground - 9), Vector2i(cx + 3, ground - 21), Vector2i(cx + 1, ground - 2)]:
		_put(img, p.x, p.y, Color("#3d4a3a"))

## A hawthorn, crown dragged east by the wind
static func _hawthorn(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Vector2(28, ridge_y(28) + 1)
	_branch(img, base, -PI / 2.0 + 0.45, 18.0, 2.6, 0, rng)

static func _branch(img: Image, from: Vector2, angle: float, length: float, width: float, depth: int, rng: RandomNumberGenerator) -> void:
	var to := from + Vector2(cos(angle), sin(angle)) * length
	var steps := int(length * 2)
	for i in steps + 1:
		var p := from.lerp(to, i / float(steps))
		var w := lerpf(width, width * 0.6, i / float(steps))
		for dx in range(-int(w), int(w) + 1):
			for dy in range(-int(w / 2.0), int(w / 2.0) + 1):
				if Vector2(dx, dy * 2).length() <= w:
					_put(img, int(p.x) + dx, int(p.y) + dy, SILHOUETTE)
		_blend(img, int(p.x), int(p.y - w), RIM, 0.25 if depth < 2 else 0.15)
	if depth >= 5 or length < 2.5:
		return
	# Every branch bends downwind (to the right) and the crown stays low and dense
	for k in (3 if depth < 3 else 2):
		var spread := rng.randf_range(-0.7, 0.5)
		var a := lerpf(angle + spread, 0.15, 0.3)
		_branch(img, to, a, length * rng.randf_range(0.55, 0.7), maxf(0.5, width * 0.6), depth + 1, rng)

## A character from the game's sprite sheets, dark against the sky, cold light on its top edges
static func _figure(img: Image, kind: String, cx: int, feet: int, col: int) -> void:
	var fs := CharacterArt.frame_size(kind)
	var sheet := CharacterArt.get_sheet(kind).get_image()
	var frame := sheet.get_region(Rect2i(col * fs.x, CharacterArt.ROW_SIDE * fs.y, fs.x, fs.y))
	var ox := cx - fs.x / 2
	var oy := feet - CharacterArt.feet_y(kind)
	for y in fs.y:
		for x in fs.x:
			if frame.get_pixel(x, y).a < 0.5:
				continue
			var lit_top := y == 0 or frame.get_pixel(x, y - 1).a < 0.5
			_put(img, ox + x, oy + y, RIM if lit_top else SILHOUETTE)

# --- Lettering -------------------------------------------------------------
# Drawn at painting resolution and laid over it at the same pixel size, so the
# words read as part of the picture rather than floating on top of it.

## Ash-grey letters, with the last rows heated from beneath as if embers lay under them
const TITLE_RAMP := ["#d9d4c4", "#c6c0ae", "#aea896", "#959080", "#7f7a6c", "#8a5a3a", "#b8461c"]
const TITLE_EDGE := Color("#060707")

## "Embers of Grace" in the broken book-hand, ash on top and embers beneath.
## `ramp` recolors it (the menu's leather spine uses a dull gilt).
static func title_image(ramp: Array = TITLE_RAMP, edge: Color = TITLE_EDGE, glow: Color = Color(0.72, 0.28, 0.1, 0.4)) -> Image:
	var m := PixelFont.mask("Embers of Grace", PixelFont.TITLE, 1, 4)
	var pad := 3
	var w := m.get_width() + pad * 2
	var h := m.get_height() + pad * 2
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var solid := func(x: int, y: int) -> bool:
		x -= pad
		y -= pad
		return x >= 0 and y >= 0 and x < m.get_width() and y < m.get_height() and m.get_pixel(x, y).a > 0.5
	for y in h:
		for x in w:
			if solid.call(x, y):
				var t := clampf((y - pad) / float(m.get_height() - 1), 0.0, 1.0) * (ramp.size() - 1)
				var band := mini(int(t), ramp.size() - 2)
				var c: String = ramp[band + 1] if (t - band) > _threshold(x, y) else ramp[band]
				img.set_pixel(x, y, Color(c))
				continue
			var edge_px := false
			for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
				if solid.call(x + d.x, y + d.y):
					edge_px = true
			if edge_px or solid.call(x - 1, y - 1):
				img.set_pixel(x, y, edge)
				continue
			# A few hot specks under the bottom of the letters only
			if glow.a > 0.0 and y > h - pad - 4 and (solid.call(x, y - 2) or solid.call(x, y - 1)) \
					and 0.35 > _threshold(x, y):
				img.set_pixel(x, y, glow)
	return img

## A line of small capitals in one color, with a dark shadow beneath
static func caps_image(text: String, color: Color, shadow: Color = Color(0.02, 0.02, 0.02, 0.85)) -> Image:
	var m := PixelFont.mask(text, PixelFont.CAPS, 1, 4)
	var img := Image.create(m.get_width() + 1, m.get_height() + 1, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in m.get_height():
		for x in m.get_width():
			if m.get_pixel(x, y).a > 0.5:
				img.set_pixel(x + 1, y + 1, shadow)
	for y in m.get_height():
		for x in m.get_width():
			if m.get_pixel(x, y).a > 0.5:
				img.set_pixel(x, y, color)
	return img
