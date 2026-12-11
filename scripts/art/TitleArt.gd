class_name TitleArt
extends RefCounted

## The title screen painting, drawn in code at 320x180 and shown at 4x so it matches
## the game's pixel art. Dusk over the moors: a dithered sky burning red at the horizon,
## a hazed moon, layered hills with mist between them, the broken tower of Hallowmere
## on the far ridge with an ember still in its window, and on the near ridge a dead
## tree, a horse, Aldric and Elara, dark against the glow.
## The animated parts (embers, falling lights, fog, the window's flicker) are drawn
## over it by the title screen; window() and ridge_y() say where things are.

const W := 320
const H := 180
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

const MOON := Vector2i(54, 34)

const SKY := ["#06050c", "#0e0a18", "#1b0f22", "#2f1328", "#4b1a26", "#71261f", "#9a3a1f", "#c2582a"]
const SILHOUETTE := Color("#0a060a")
const RIM := Color("#7a3322")

static func build() -> Image:
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1349
	_sky(img)
	_stars(img, rng)
	_moon(img)
	_hills(img, 7, 112.0, 10.0, 0.018, Color("#2a1220"), Color("#3a1826"))
	_abbey(img)
	_mist(img, 116, 12, Color("#7a3a3a"), 0.22)
	_hills(img, 21, 132.0, 7.0, 0.03, Color("#1a0c16"), Color("#24101c"))
	_mist(img, 134, 10, Color("#5a2a32"), 0.18)
	_hills(img, 33, 147.0, 4.0, 0.045, Color("#120810"), Color("#160a12"))
	_near_ridge(img)
	_tree(img, rng)
	_figure(img, "horse", 66, ridge_y(66) + 1, 0)
	_figure(img, "knight", 92, ridge_y(92) + 1, 0)
	_figure(img, "cleric", 106, ridge_y(106) + 1, 1)
	return img

static func _hex(c: String) -> Color:
	return Color(c)

static func _threshold(x: int, y: int) -> float:
	return (BAYER[(y % 4) * 4 + (x % 4)] + 0.5) / 16.0

static func _blend(img: Image, x: int, y: int, c: Color, a: float) -> void:
	if x < 0 or y < 0 or x >= W or y >= H:
		return
	img.set_pixel(x, y, img.get_pixel(x, y).lerp(c, clampf(a, 0.0, 1.0)))

## Ordered-dithered vertical gradient through the SKY bands, brightest just above the hills
static func _sky(img: Image) -> void:
	var top := 0.0
	var bottom := 128.0
	for y in H:
		var t := clampf((y - top) / (bottom - top), 0.0, 1.0)
		t = pow(t, 1.6) * (SKY.size() - 1)
		for x in W:
			# A wider glow to the right, under the abbey
			var glow := clampf(1.0 - abs(x - 240.0) / 260.0, 0.0, 1.0) * 0.9
			var tt := clampf(t + glow * (t / (SKY.size() - 1)) * 1.4, 0.0, SKY.size() - 1.001)
			var band := int(tt)
			var frac := tt - band
			var c: String = SKY[band + 1] if frac > _threshold(x, y) else SKY[band]
			img.set_pixel(x, y, Color(c))

static func _stars(img: Image, rng: RandomNumberGenerator) -> void:
	for i in 90:
		var x := rng.randi_range(0, W - 1)
		var y := rng.randi_range(0, 80)
		var fade := 1.0 - y / 90.0
		var b := rng.randf_range(0.25, 0.8) * fade
		_blend(img, x, y, Color("#e8e0ff"), b)
		if b > 0.6:
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				_blend(img, x + d.x, y + d.y, Color("#c8c0ff"), b * 0.3)

static func _moon(img: Image) -> void:
	var c := MOON
	for y in range(c.y - 26, c.y + 27):
		for x in range(c.x - 26, c.x + 27):
			var d := Vector2(x - c.x, y - c.y).length()
			if d <= 8.5:
				# Lit from the lower right (the glow), shadowed upper left
				var shade := Vector2(x - c.x + 3, y - c.y + 2).length() / 10.0
				var col := Color("#efe3c8").lerp(Color("#a89a92"), clampf(shade - 0.25, 0.0, 1.0))
				if (x * 7 + y * 13) % 11 == 0 and d < 6:
					col = col.darkened(0.12)   # pocks
				img.set_pixel(x, y, col)
			elif d < 26:
				# Haze, dithered
				var a := pow(1.0 - (d - 8.5) / 17.5, 2.0) * 0.55
				if a > _threshold(x, y) * 0.9:
					_blend(img, x, y, Color("#8a7a8a"), 0.35)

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
			img.set_pixel(x, y, edge if y == top else fill)

## The far ridge's height at x (where the abbey stands)
static func _far_top(x: int) -> int:
	return int(112.0 + _ridge_noise(7, 0.018).get_noise_1d(x) * 20.0)

## Where the ember glows in Hallowmere's tower, in painting pixels
static func window() -> Vector2i:
	return Vector2i(247, _far_top(250) - 22)

## Hallowmere: a long roof, a broken tower, a lancet window with an ember in it
static func _abbey(img: Image) -> void:
	var col := Color("#1e0c18")
	var ground := _far_top(250)
	# Nave
	for x in range(222, 262):
		for y in range(ground - 9, ground + 2):
			img.set_pixel(x, y, col)
	# Roof, broken off partway
	for i in 20:
		for x in range(222 + i, 262 - i):
			if x < 252 or i < 4:
				img.set_pixel(x, ground - 10 - i / 2, col)
	# Tower, its top ragged
	for x in range(242, 252):
		var top: int = ground - 34 + [0, 2, 1, 4, 6, 3, 7, 9, 8, 12][x - 242]
		for y in range(top, ground):
			img.set_pixel(x, y, col)
	# Buttresses
	for x in [224, 232, 240]:
		for y in range(ground - 12, ground):
			img.set_pixel(x, y, col)
	# The window
	var WINDOW := window()
	for y in range(WINDOW.y - 3, WINDOW.y + 3):
		img.set_pixel(WINDOW.x, y, Color("#ff9a3a"))
		img.set_pixel(WINDOW.x + 1, y, Color("#e0602a"))
	img.set_pixel(WINDOW.x, WINDOW.y - 4, Color("#c04a20"))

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

static func _near_ridge(img: Image) -> void:
	for x in W:
		var top := ridge_y(x)
		for y in range(top, H):
			img.set_pixel(x, y, SILHOUETTE)
		# Grass tufts and a rim of glow along the crest
		_blend(img, x, top, RIM, 0.55)
		if (x * 31) % 7 == 0:
			img.set_pixel(x, top - 1, SILHOUETTE)
			_blend(img, x, top - 1, RIM, 0.3)

static func _tree(img: Image, rng: RandomNumberGenerator) -> void:
	var base := Vector2(26, ridge_y(26) + 1)
	_branch(img, base, -PI / 2.0 + 0.08, 30.0, 3.2, 0, rng)

static func _branch(img: Image, from: Vector2, angle: float, length: float, width: float, depth: int, rng: RandomNumberGenerator) -> void:
	var to := from + Vector2(cos(angle), sin(angle)) * length
	var steps := int(length * 2)
	for i in steps + 1:
		var p := from.lerp(to, i / float(steps))
		var w := lerpf(width, width * 0.6, i / float(steps))
		for dx in range(-int(w), int(w) + 1):
			for dy in range(-int(w / 2.0), int(w / 2.0) + 1):
				if Vector2(dx, dy * 2).length() <= w:
					var px := int(p.x) + dx
					var py := int(p.y) + dy
					if px >= 0 and py >= 0 and px < W and py < H:
						img.set_pixel(px, py, SILHOUETTE)
		# Light catches the right side of the trunk
		_blend(img, int(p.x + w), int(p.y), RIM, 0.35 if depth < 2 else 0.2)
	if depth >= 4 or length < 4:
		return
	var n := 2 if depth < 2 else rng.randi_range(1, 2)
	for k in n:
		var spread := rng.randf_range(0.35, 0.75) * (1 if k == 0 else -1)
		_branch(img, to, angle + spread, length * rng.randf_range(0.55, 0.72), maxf(0.5, width * 0.6), depth + 1, rng)

## A character from the game's sprite sheets, as a silhouette rimmed with the glow behind it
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
			var px := ox + x
			var py := oy + y
			if px < 0 or py < 0 or px >= W or py >= H:
				continue
			var lit_right := x + 1 >= fs.x or frame.get_pixel(x + 1, y).a < 0.5
			var lit_top := y == 0 or frame.get_pixel(x, y - 1).a < 0.5
			var c := SILHOUETTE
			if lit_right:
				c = RIM.lerp(Color("#c0582a"), 0.3)
			elif lit_top:
				c = SILHOUETTE.lerp(RIM, 0.6)
			img.set_pixel(px, py, c)
