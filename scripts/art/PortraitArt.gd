class_name PortraitArt
extends RefCounted

## Dialogue portraits: 74x74 head-and-shoulders busts, shown at 2x in the dialogue box.
##
## The busts use the same shape renderer as the character sprites (CharacterArt), so
## they share its lighting, hue-shifted tone ramps and colored outline. Each one sits
## on a painted backdrop that hints at where the character is met (a dusk road, the
## chapel, the village), drawn with ordered dithering, a light source, a rim light on
## the figure and a vignette.
##
## Illustrated portraits override these: put a PNG at
## res://assets/portraits/<id>.png and the dialogue box uses it instead.

const SIZE := 74
const PORTRAIT_DIR := "res://assets/portraits/"
const BAYER := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

static var _cache: Dictionary = {}

## Returns an illustrated portrait if one exists, otherwise the generated one
static func get_portrait(id: String) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	var path := PORTRAIT_DIR + id + ".png"
	var tex: Texture2D
	if ResourceLoader.exists(path):
		tex = load(path)
	else:
		tex = ImageTexture.create_from_image(build_image(id))
	_cache[id] = tex
	return tex

static func build_image(id: String) -> Image:
	var shapes: Array = []
	var scene := "plain"
	match id:
		"aldric": scene = _aldric(shapes)
		"elara": scene = _elara(shapes)
		"wat": scene = _wat(shapes)
		"maud": scene = _maud(shapes)
		"gravedigger": scene = _gravedigger(shapes)
		"brigand_hungry": scene = _brigand_hungry(shapes)
		"brigand_thin": scene = _brigand_thin(shapes)
		"sick_man": scene = _sick_man(shapes)
		"osric": scene = _osric(shapes)
		"perrin": scene = _perrin(shapes)
		"sergeant": scene = _sergeant(shapes)
		"hobb": scene = _hobb(shapes)
		"aylward": scene = _aylward(shapes)
		"agnes": scene = _agnes(shapes)
		"merchant": scene = _merchant(shapes)
		"corwin": scene = _corwin(shapes)
		"linnet": scene = _linnet(shapes)
		_: scene = _stranger(shapes)
	var fs := Vector2i(SIZE, SIZE)
	var figure := CharacterArt.render(shapes, fs)
	var sc: Dictionary = _scene(scene)
	var img := _backdrop(sc)
	_rim_light(figure, sc)
	img.blend_rect(figure, Rect2i(Vector2i.ZERO, fs), Vector2i.ZERO)
	_vignette(img)
	return img

static func _c(hex: String) -> Color:
	return Color(hex)

# --- Shared features ---------------------------------------------------------
# Coordinates are relative to the bottom center of the frame (y is negative upward),
# as in CharacterArt. The head sits around y = -40, the shoulders fill the bottom.

## Ears, head and neck. Returns the skin material.
static func _head(o: Array, skin_c: Color, hy: float = -40.0, rx: float = 11.0, ry: float = 13.0, ears: bool = true) -> Dictionary:
	var skin := CharacterArt.mat(skin_c, "skin")
	if ears:
		for side in [-1, 1]:
			o.append(CharacterArt.ellipse(side * (rx - 0.2), hy + 1.0, 2.4, 3.4, skin, 1.6))
	o.append(CharacterArt.ellipse(0, hy, rx, ry, skin, 2.0))
	o.append(CharacterArt.box(-4.5, hy + ry - 6.0, 4.5, -14.0, skin, 1.4, {"tone": -1}))
	return skin

## Shoulders and chest
static func _shoulders(o: Array, c: Color, kind: String = "cloth", pattern: String = "", rx: float = 33.0) -> Dictionary:
	var m := CharacterArt.mat(c, kind)
	var opts := {}
	if pattern != "":
		opts["pattern"] = pattern
	o.append(CharacterArt.ellipse(0, 10, rx, 29, m, 1.0, opts))
	return m

## Two eyes. ey is the top row of the eye; s is half the distance between them.
## opts: tall (rows of iris), lid (heavy upper lid), glow, white, lash
static func _eyes(o: Array, ey: int, iris: Color, skin: Dictionary, s: int = 5, opts: Dictionary = {}) -> void:
	var tall: int = opts.get("tall", 2)
	var lash: Color = opts.get("lash", Color(0.12, 0.07, 0.08))
	var white: Color = opts.get("white", Color(0.91, 0.88, 0.82))
	var lid: bool = opts.get("lid", false)
	for side in [-1, 1]:
		var x0: int = -s - 2 if side < 0 else s - 1
		# lash line, a touch longer at the outer corner
		for x in range(x0, x0 + 4):
			o.append(CharacterArt.px(x, ey - 1, lash, 9))
		o.append(CharacterArt.px(x0 - 1 if side < 0 else x0 + 4, ey, lash, 9))
		for r in tall:
			var y := ey + r
			o.append(CharacterArt.px(x0 if side > 0 else x0 + 3, y, white.darkened(0.15), 9))
			o.append(CharacterArt.px(x0 + 3 if side > 0 else x0, y, white, 9))
			var ic := iris if r < tall - 1 else iris.lightened(0.15)
			o.append(CharacterArt.px(x0 + 1, y, ic, 9))
			o.append(CharacterArt.px(x0 + 2, y, ic, 9))
		# pupil and catch-light
		o.append(CharacterArt.px(x0 + 2, ey, iris.darkened(0.6), 9.5))
		if opts.get("glow", false):
			o.append(CharacterArt.px(x0 + 1, ey, Color(1.0, 0.85, 0.5), 9.6))
			o.append(CharacterArt.halo(x0 + 2.0, ey + 1.0, 4.5, Color(1.0, 0.25, 0.1), 0.75))
		else:
			o.append(CharacterArt.px(x0 + 1, ey, Color(1, 1, 1).lerp(iris, 0.15), 9.6))
		if lid:
			for x in range(x0, x0 + 4):
				o.append(CharacterArt.px(x, ey - 2, skin.ramp[1], 9))
		# lower lid crease
		o.append(CharacterArt.px(x0 + 1, ey + tall, skin.ramp[1], 9))
		o.append(CharacterArt.px(x0 + 2, ey + tall, skin.ramp[1], 9))

## Brows. tilt: 1 angry (inner ends low), -1 worried (inner ends high), 0 level
static func _brows(o: Array, y: int, c: Color, s: int = 5, tilt: int = 0, thick: bool = false) -> void:
	for side in [-1, 1]:
		for i in 5:
			# i = 0 is the inner end
			var x: int = (s - 2 + i) if side > 0 else -(s - 2 + i) - 1
			var dy := 0
			if tilt == 1:
				dy = 1 if i == 0 else (0 if i < 3 else -1)
			elif tilt == -1:
				dy = -1 if i == 0 else (0 if i < 4 else 1)
			else:
				dy = 1 if i == 4 else 0
			o.append(CharacterArt.px(x, y + dy, c, 9))
			if thick and i < 4:
				o.append(CharacterArt.px(x, y + dy + 1, c.lerp(Color.BLACK, 0.1), 9))

## A nose drawn by its shadow: the far side of the bridge, the tip and nostrils
static func _nose(o: Array, ey: int, skin: Dictionary, length: int = 5) -> void:
	for i in range(1, length):
		o.append(CharacterArt.px(1, ey + i, skin.ramp[1], 8.5))
	o.append(CharacterArt.px(0, ey + length - 1, skin.ramp[3], 8.6))
	o.append(CharacterArt.px(-2, ey + length, skin.ramp[1], 8.5))
	o.append(CharacterArt.px(-1, ey + length, skin.ramp[0], 8.5))
	o.append(CharacterArt.px(1, ey + length, skin.ramp[0], 8.5))
	o.append(CharacterArt.px(2, ey + length, skin.ramp[1], 8.5))

## A mouth. curve: 1 smile, -1 frown, 0 set; smirk lifts only the right corner.
static func _mouth(o: Array, y: int, w: int, lip: Color, skin: Dictionary, curve: int = 0, smirk: bool = false) -> void:
	var x0 := -w / 2
	for x in range(x0, x0 + w):
		var edge := x == x0 or x == x0 + w - 1
		var dy := 0
		if edge and curve != 0:
			dy = -curve
		if smirk and x == x0 + w - 1:
			dy = -1
		o.append(CharacterArt.px(x, y + dy, lip.darkened(0.15) if edge else lip.darkened(0.4), 9))
	# lower lip catches the light
	for x in range(x0 + 1, x0 + w - 1):
		o.append(CharacterArt.px(x, y + 1, lip, 8.8))
	o.append(CharacterArt.px(x0 + 1, y + 2, skin.ramp[1], 8.6))
	o.append(CharacterArt.px(x0 + w - 2, y + 2, skin.ramp[1], 8.6))

static func _dots(o: Array, pts: Array, c: Color, z: float = 9.0) -> void:
	for p in pts:
		o.append(CharacterArt.px(p[0], p[1], c, z))

# --- Characters ----------------------------------------------------------------

static func _aldric(o: Array) -> String:
	# A knight gone to seed: mail coif, faded blue surcoat, a scar, three days of stubble
	var mail := CharacterArt.mat(_c("#8a8f9c"), "metal")
	var blue := CharacterArt.mat(_c("#3d5a8c"))
	var gold := CharacterArt.mat(_c("#c9a659"), "metal")
	_shoulders(o, _c("#8a8f9c"), "metal", "mail", 34)
	o.append(CharacterArt.ellipse(0, -41, 15.5, 17.5, mail, 0.5, {"pattern": "mail"}))          # coif
	o.append(CharacterArt.taper(0, -29, 11.5, -14, 22, mail, 1.5, {"pattern": "mail"}))        # coif drape
	o.append(CharacterArt.taper(0, -12, 13, 3, 22, blue, 1.6))                                   # surcoat
	o.append(CharacterArt.line(Vector2(-12.5, -12), Vector2(12.5, -12), 1.6, gold, 1.7))
	var skin := _head(o, _c("#d9a27e"), -39.5, 10.0, 12.0, false)
	o.append(CharacterArt.ellipse(0, -48.5, 12.5, 6.5, mail, 2.5, {"clip": [-99, -99, 99, -47.2], "pattern": "mail"}))
	o.append(CharacterArt.ellipse(0, -30.5, 8.8, 4.6, CharacterArt.mat(_c("#d9a27e").darkened(0.2), "skin"), 2.2,
		{"clip": [-99, -33.0, 99, 99], "pattern": "weave"}))                                     # stubble
	_eyes(o, -41, _c("#4a3426"), skin, 4, {"lid": true})
	_brows(o, -44, _c("#4a3226"), 4, 0, true)
	_nose(o, -41, skin, 5)
	_mouth(o, -32, 6, _c("#9a5a4a"), skin, -1)
	_dots(o, [[-6, -38], [-5, -38], [3, -38], [4, -38]], skin.ramp[1], 8.4)             # tired eyes
	var scar: Color = skin.ramp[3].lerp(Color(0.86, 0.55, 0.5), 0.5)
	_dots(o, [[-9, -46], [-8, -45], [-8, -40], [-8, -39], [-7, -38], [-7, -37]], scar, 9.8)
	return "road"

static func _elara(o: Array) -> String:
	# A young woman: long auburn hair with a lock gone white, a pale robe, the staff's light beside her
	var hair := CharacterArt.mat(_c("#a8461f"), "hair")
	_shoulders(o, _c("#e8dcc0"), "cloth", "", 30)
	o.append(CharacterArt.ellipse(0, -41, 14.5, 16.0, hair, 0.5))
	o.append(CharacterArt.taper(0, -40, 14.5, -16, 16.5, hair, 0.6))
	var skin := _head(o, _c("#f2c7a5"), -39.0, 10.0, 13.0)
	o.append(CharacterArt.ellipse(0, -17.5, 5.5, 3.0, skin, 1.45))                               # neckline
	o.append(CharacterArt.line(Vector2(-6.5, -18), Vector2(6.5, -18), 1.4, CharacterArt.mat(_c("#4a6fae")), 1.5))
	# hair over the brow and falling past the shoulders
	o.append(CharacterArt.ellipse(0.5, -49.5, 13.0, 8.0, hair, 2.5, {"clip": [-99, -99, 99, -45.5]}))
	o.append(CharacterArt.ellipse(-5, -46, 5.5, 3.5, hair, 2.6, {"clip": [-99, -99, 99, -44.5]}))
	o.append(CharacterArt.line(Vector2(-11, -44), Vector2(-14, -12), 5.5, hair, 2.4))
	o.append(CharacterArt.line(Vector2(11, -44), Vector2(13.5, -14), 5.0, hair, 2.4, {"tone": -1}))
	o.append(CharacterArt.line(Vector2(-6.5, -50), Vector2(-11.0, -44), 2.2, CharacterArt.mat(_c("#efe6d8"), "hair"), 2.7))
	o.append(CharacterArt.line(Vector2(-11.0, -44), Vector2(-14.0, -13), 2.2, CharacterArt.mat(_c("#efe6d8"), "hair"), 2.7))
	_eyes(o, -41, _c("#3f74c9"), skin, 4, {"lid": true})
	_brows(o, -44, _c("#7a3a1e"), 4, 0)
	_nose(o, -41, skin, 6)
	_mouth(o, -31, 5, _c("#b8685c"), skin)
	_dots(o, [[-6, -38], [-5, -38], [3, -38], [4, -38]], skin.ramp[1], 8.4)             # she hasn't slept
	# the staff's glow, low on the right
	o.append(CharacterArt.line(Vector2(25, 4), Vector2(25, -18), 2.6, CharacterArt.mat(_c("#7a5a3c"), "wood"), 1.8))
	o.append(CharacterArt.ellipse(25, -21, 3.2, 3.2, CharacterArt.mat(_c("#ffe9a0"), "glow"), 1.9))
	o.append(CharacterArt.halo(25, -21, 16, Color(1.0, 0.85, 0.45), 0.55))
	return "chapel_warm"

static func _wat(o: Array) -> String:
	# Wat: a small boy with straw hair and freckles, holding his nerve
	var hair := CharacterArt.mat(_c("#d6a84a"), "hair")
	_shoulders(o, _c("#5e7a44"), "cloth", "", 27)
	o.append(CharacterArt.ellipse(0, -42, 13.5, 13.5, hair, 0.5))
	var skin := _head(o, _c("#f0c09c"), -38.0, 11.5, 12.0)
	o.append(CharacterArt.taper(0, -19, 5, -14, 7, skin, 1.45))
	var lace := CharacterArt.mat(_c("#3e5230"))
	o.append(CharacterArt.line(Vector2(-6, -19), Vector2(0, -10), 1.4, lace, 1.6))
	o.append(CharacterArt.line(Vector2(6, -19), Vector2(0, -10), 1.4, lace, 1.6))
	o.append(CharacterArt.ellipse(0, -47, 13.5, 8.5, hair, 2.5, {"clip": [-99, -99, 99, -43.5]}))
	# tufts sticking out every which way, and a fringe that wants cutting
	o.append(CharacterArt.ellipse(-3, -53, 8.5, 4.5, hair, 2.44))
	for p in [[-11, -49, -15, -50], [1, -55, 4, -58], [10, -48, 13, -46]]:
		o.append(CharacterArt.line(Vector2(p[0], p[1]), Vector2(p[2], p[3]), 3.0, hair, 2.45))
	for p in [[-7, -46, -8, -42], [-2, -46, -3, -43], [3, -46, 4, -43], [8, -46, 10, -42]]:
		o.append(CharacterArt.line(Vector2(p[0], p[1]), Vector2(p[2], p[3]), 2.4, hair, 2.55))
	_eyes(o, -39, _c("#5a3a26"), skin, 5, {"tall": 3})
	_brows(o, -42, _c("#a07a3a"), 5, -1)
	_nose(o, -39, skin, 4)
	# a small, nervous mouth
	_dots(o, [[-1, -31], [0, -31]], _c("#7a3a30"), 9)
	_dots(o, [[-1, -30], [0, -30]], _c("#c97a6a"), 9)
	var fr: Color = skin.ramp[3].lerp(_c("#b0643c"), 0.55)
	_dots(o, [[-8, -35], [-6, -34], [-7, -33], [-4, -35], [4, -35], [6, -34], [7, -35], [5, -33]], fr, 8.7)
	return "village"

static func _maud(o: Array) -> String:
	# Maud: an older village woman in a wimple, plum dress, a worried mouth
	var linen := CharacterArt.mat(_c("#ebe4d2"))
	_shoulders(o, _c("#6e4256"), "cloth", "", 32)
	o.append(CharacterArt.ellipse(0, -40, 15.5, 17.5, linen, 0.5))
	o.append(CharacterArt.taper(0, -29, 12, -12, 24, linen, 1.5))
	var skin := _head(o, _c("#e0ae8e"), -39.0, 9.8, 12.0, false)
	o.append(CharacterArt.ellipse(0, -48.5, 12.0, 6.0, linen, 2.5, {"clip": [-99, -99, 99, -46.5]}))
	o.append(CharacterArt.ellipse(0, -24.5, 9.0, 4.0, linen, 2.3, {"clip": [-99, -27.6, 99, 99]}))
	o.append(CharacterArt.taper(0, -10, 9, 3, 12, CharacterArt.mat(_c("#cfc4a6")), 1.6))          # apron bib
	_eyes(o, -41, _c("#3a2a22"), skin, 4)
	_brows(o, -44, _c("#7a6a60"), 4, -1)
	_nose(o, -41, skin, 5)
	_mouth(o, -32, 5, _c("#a06a62"), skin, -1)
	# lines of age
	_dots(o, [[-8, -40], [-8, -38], [7, -40], [7, -38]], skin.ramp[1], 8.4)
	_dots(o, [[-4, -34], [-4, -33], [3, -34], [3, -33]], skin.ramp[1], 8.4)
	return "village"

static func _gravedigger(o: Array) -> String:
	# The gravedigger: felt cap, grey stubble, gaunt cheeks, a leather apron
	var felt := CharacterArt.mat(_c("#5a4a36"))
	var grey := CharacterArt.mat(_c("#8a8478"), "hair")
	var leather := CharacterArt.mat(_c("#6e4c30"), "leather")
	_shoulders(o, _c("#5e5a48"), "cloth", "", 33)
	o.append(CharacterArt.taper(0, -10, 9, 3, 13, leather, 1.4))
	o.append(CharacterArt.line(Vector2(-9, -10), Vector2(-15, -19), 2.0, leather, 1.45))
	o.append(CharacterArt.line(Vector2(9, -10), Vector2(15, -19), 2.0, leather, 1.45))
	var skin := _head(o, _c("#c99878"), -39.5, 10.5, 13.5)
	for side in [-1, 1]:
		o.append(CharacterArt.ellipse(side * 10.0, -42.0, 2.8, 5.0, grey, 2.3))
	o.append(CharacterArt.ellipse(0, -48.5, 12.5, 8.0, felt, 2.5, {"clip": [-99, -99, 99, -46.0]}))
	o.append(CharacterArt.box(-14, -47.0, 13, -44.6, felt, 2.6, {"tone": -1}))
	o.append(CharacterArt.ellipse(0, -30, 8.6, 5.0, CharacterArt.mat(_c("#9a9488"), "skin"), 2.2,
		{"clip": [-99, -33.0, 99, 99], "pattern": "weave"}))
	_eyes(o, -41, _c("#3a3028"), skin, 4, {"lid": true, "tall": 1})
	_brows(o, -43, _c("#aaa498"), 4, 0, true)
	_nose(o, -41, skin, 6)
	_mouth(o, -32, 5, _c("#8a5a4a"), skin)
	_dots(o, [[-8, -36], [-8, -35], [-7, -34], [7, -36], [7, -35], [6, -34]], skin.ramp[1], 8.3)   # hollow cheeks
	_dots(o, [[6, -38], [7, -37]], _c("#6a5038"), 9)                                       # earth on the cheek
	return "graves"

static func _brigand_hungry(o: Array) -> String:
	# The Hungry Brigand: hooded and bearded, scowling
	var hood := CharacterArt.mat(_c("#5c3a24"))
	var beard := CharacterArt.mat(_c("#3a2618"), "hair")
	_shoulders(o, _c("#8c3f22"), "cloth", "weave", 34)
	o.append(CharacterArt.ellipse(0, -42, 16.0, 18.5, hood, 0.5, {"pattern": "weave"}))
	o.append(CharacterArt.taper(0, -28, 13, -13, 25, hood, 1.5, {"pattern": "weave"}))
	var skin := _head(o, _c("#c48c6c"), -39.0, 10.0, 12.0, false)
	o.append(CharacterArt.ellipse(0, -49.5, 13.0, 7.5, hood, 2.5, {"clip": [-99, -99, 99, -46.8], "pattern": "weave"}))
	o.append(CharacterArt.ellipse(0, -30.0, 10.0, 8.0, beard, 2.3, {"clip": [-99, -35.5, 99, 99]}))
	o.append(CharacterArt.ellipse(0, -34.0, 6.0, 2.2, beard, 2.4))
	_dots(o, [[-2, -32], [-1, -32], [0, -32], [1, -32]], _c("#2a1210"), 9)
	_dots(o, [[-1, -31], [0, -31]], _c("#8a4a3a"), 9)
	_eyes(o, -41, _c("#2a1a14"), skin, 4, {"lid": true})
	_brows(o, -44, _c("#3a2618"), 4, 1, true)
	_nose(o, -41, skin, 5)
	_dots(o, [[-1, -45], [0, -45]], skin.ramp[1], 9)                                       # knitted brow
	return "forest"

static func _brigand_thin(o: Array) -> String:
	# The Thin Brigand: cropped hair, a long hungry face, a sly half-smile, the spear
	var hair := CharacterArt.mat(_c("#3b3226"), "hair")
	var wood := CharacterArt.mat(_c("#6a4a2c"), "wood")
	o.append(CharacterArt.line(Vector2(19, 4), Vector2(27, -62), 2.6, wood, 0.3))
	o.append(CharacterArt.taper(27.3, -72, 0.5, -61, 2.4, CharacterArt.mat(_c("#9aa0aa"), "metal"), 0.35))
	_shoulders(o, _c("#6b6a3a"), "cloth", "", 31)
	o.append(CharacterArt.ellipse(0, -43, 12.5, 13.5, hair, 0.5))
	var skin := _head(o, _c("#d4a080"), -39.0, 10.0, 14.0)
	o.append(CharacterArt.taper(0, -18.5, 5, -13, 8, skin, 1.45))
	o.append(CharacterArt.ellipse(0, -50.0, 11.5, 7.0, hair, 2.5, {"clip": [-99, -99, 99, -47.8]}))
	_eyes(o, -42, _c("#2a2a1a"), skin, 4, {"lid": true})
	_brows(o, -45, _c("#2e2418"), 4, 0)
	_dots(o, [[3, -46], [4, -46]], _c("#2e2418"), 9.2)                                     # one brow raised
	_nose(o, -42, skin, 6)
	_mouth(o, -31, 6, _c("#9a6050"), skin, 0, true)
	_dots(o, [[-7, -36], [-7, -35], [-6, -34], [6, -36], [6, -35], [5, -34]], skin.ramp[1], 8.3)
	return "forest"

static func _sick_man(o: Array) -> String:
	# The sick man: sallow and sweating, eyes half closed, the swelling at his neck
	var hair := CharacterArt.mat(_c("#4a3a2c"), "hair")
	_shoulders(o, _c("#b8ae96"), "cloth", "", 33)
	o.append(CharacterArt.ellipse(0, -43, 12.5, 13.0, hair, 0.5))
	var skin := _head(o, _c("#c6b08c"), -39.0, 10.5, 13.0)
	o.append(CharacterArt.taper(0, -18.5, 6, -12, 9, skin, 1.45))
	o.append(CharacterArt.ellipse(0, -49.5, 12.0, 7.0, hair, 2.5, {"clip": [-99, -99, 99, -46.5]}))
	for p in [[-8, -47, -10, -42], [-3, -47, -4, -43], [6, -47, 8, -43]]:
		o.append(CharacterArt.line(Vector2(p[0], p[1]), Vector2(p[2], p[3]), 1.8, hair, 2.55))
	o.append(CharacterArt.ellipse(7, -24, 3.2, 2.6, CharacterArt.mat(_c("#6a3a4a"), "skin"), 2.4))   # bubo
	_eyes(o, -40, _c("#3a3a2a"), skin, 4, {"lid": true, "tall": 1, "white": _c("#d8d0b0")})
	_dots(o, [[-6, -38], [-5, -38], [-4, -38], [3, -38], [4, -38], [5, -38]], _c("#7a6460"), 8.4)  # dark rings
	_brows(o, -43, _c("#3a2c22"), 4, -1)
	_nose(o, -40, skin, 5)
	_mouth(o, -31, 5, _c("#8a7a70"), skin, -1)
	_dots(o, [[-6, -46], [5, -45], [-8, -34], [7, -36]], _c("#f4f0e0"), 9.9)          # sweat
	return "chapel_dim"

static func _osric(o: Array) -> String:
	# Father Osric: tonsured, gaunt, black cassock, eyes like coals
	_shoulders(o, _c("#24202a"), "cloth", "", 32)
	var hair := CharacterArt.mat(_c("#8a847c"), "hair")
	var skin := _head(o, _c("#d8c4b0"), -39.5, 10.0, 13.5)
	# the tonsure: a shaved crown, a ring of grey hair round the head
	o.append(CharacterArt.ellipse(0, -46.0, 11.2, 4.2, hair, 2.45, {"clip": [-99, -48.6, 99, 99]}))
	for side in [-1, 1]:
		o.append(CharacterArt.ellipse(side * 10.2, -43.0, 2.4, 4.0, hair, 2.3))
	o.append(CharacterArt.box(-5.5, -21, 5.5, -17.5, CharacterArt.mat(_c("#eeeae0")), 1.6))      # collar
	var gold := CharacterArt.mat(_c("#b8923e"), "metal")
	o.append(CharacterArt.line(Vector2(0, -11), Vector2(0, -1), 1.6, gold, 1.7))
	o.append(CharacterArt.line(Vector2(-3, -8), Vector2(3, -8), 1.6, gold, 1.7))
	_eyes(o, -41, _c("#ff3a24"), skin, 4, {"glow": true, "white": _c("#3a1a1a"), "lid": true})
	_brows(o, -44, _c("#6a6460"), 4, 1, true)
	_nose(o, -41, skin, 6)
	_mouth(o, -32, 6, _c("#8a5050"), skin, 1)
	_dots(o, [[-8, -37], [-7, -36], [-7, -35], [-6, -34], [7, -37], [6, -36], [6, -35], [5, -34]], skin.ramp[0], 8.3)
	return "infernal"

static func _perrin(o: Array) -> String:
	# Perrin: cropped dark hair sticking up, a quilted coat, wide awake and worried
	var hair := CharacterArt.mat(_c("#33241f"), "hair")
	var wood := CharacterArt.mat(_c("#6a4a2c"), "wood")
	o.append(CharacterArt.line(Vector2(-20, 4), Vector2(-26, -62), 2.6, wood, 0.3))
	o.append(CharacterArt.taper(-26.3, -72, 0.5, -61, 2.4, CharacterArt.mat(_c("#aab0ba"), "metal"), 0.35))
	_shoulders(o, _c("#b98a36"), "cloth", "weave", 31)
	o.append(CharacterArt.ellipse(0, -42, 13.0, 14.0, hair, 0.5))
	var skin := _head(o, _c("#c98f68"), -39.0, 10.3, 12.5)
	o.append(CharacterArt.taper(0, -19, 9, -13, 12, CharacterArt.mat(_c("#8c6526"), "cloth"), 1.45))       # standing collar
	o.append(CharacterArt.ellipse(0, -49.0, 12.5, 7.5, hair, 2.5, {"clip": [-99, -99, 99, -46.0]}))
	for p in [[-9, -50, -14, -55], [-3, -54, -5, -60], [4, -54, 7, -60], [10, -50, 14, -54]]:
		o.append(CharacterArt.line(Vector2(p[0], p[1]), Vector2(p[2], p[3]), 3.0, hair, 2.45))
	for p in [[-8, -47, -9, -42], [-2, -47, -1, -44], [7, -47, 9, -43]]:
		o.append(CharacterArt.line(Vector2(p[0], p[1]), Vector2(p[2], p[3]), 2.2, hair, 2.55))
	_eyes(o, -40, _c("#6a4426"), skin, 5, {"tall": 2})
	_brows(o, -44, _c("#2c1f1a"), 5, -1)
	_nose(o, -40, skin, 5)
	_mouth(o, -31, 5, _c("#a05a48"), skin, 0, true)
	_dots(o, [[5, -35], [6, -34], [7, -35]], _c("#8a3428"), 9)                                            # a graze on the cheek
	return "river"

static func _sergeant(o: Array) -> String:
	# The sergeant: a mail hood, a broken nose, no colours left to fight for
	var mail := CharacterArt.mat(_c("#4a4850"), "metal")
	_shoulders(o, _c("#6e2c24"), "cloth", "weave", 35)
	o.append(CharacterArt.ellipse(0, -41, 15.5, 17.5, mail, 0.5, {"pattern": "mail"}))
	o.append(CharacterArt.taper(0, -29, 11.5, -13, 22, mail, 1.5, {"pattern": "mail"}))
	var skin := _head(o, _c("#cf9a78"), -39.5, 10.4, 12.5, false)
	o.append(CharacterArt.ellipse(0, -48.5, 12.5, 6.5, mail, 2.5, {"clip": [-99, -99, 99, -47.0], "pattern": "mail"}))
	o.append(CharacterArt.ellipse(0, -30.5, 9.0, 5.0, CharacterArt.mat(_c("#9a7058"), "skin"), 2.2, {"clip": [-99, -33.0, 99, 99], "pattern": "weave"}))
	_eyes(o, -41, _c("#2a2a1a"), skin, 4, {"lid": true, "tall": 1})
	_brows(o, -43, _c("#3a2a20"), 4, 1, true)
	_nose(o, -41, skin, 6)
	_dots(o, [[-2, -38], [-2, -37], [2, -38]], skin.ramp[0], 8.8)
	_mouth(o, -32, 6, _c("#8a5044"), skin, -1)
	return "forest"

static func _hobb(o: Array) -> String:
	# Hobb the baker: round, floury, smiling a little too hard
	var linen := CharacterArt.mat(_c("#efe8d8"))
	var hair := CharacterArt.mat(_c("#7a5030"), "hair")
	_shoulders(o, _c("#b5653c"), "cloth", "", 36)
	o.append(CharacterArt.taper(0, -12, 11, 3, 15, linen, 1.4))
	var skin := _head(o, _c("#e0a884"), -38.5, 12.5, 13.0)
	for side in [-1, 1]:
		o.append(CharacterArt.ellipse(side * 12.0, -41.0, 2.6, 4.5, hair, 2.3))
	o.append(CharacterArt.ellipse(0, -51.5, 13.5, 7.5, linen, 2.6, {"clip": [-99, -99, 99, -46.5]}))
	o.append(CharacterArt.box(-13.5, -48.5, 13.5, -45.5, linen, 2.7, {"tone": -1}))
	_eyes(o, -40, _c("#4a3020"), skin, 5, {"lid": true})
	_brows(o, -43, _c("#7a5030"), 5, -1)
	_nose(o, -40, skin, 5)
	_mouth(o, -32, 8, _c("#a85a48"), skin, 1)
	_dots(o, [[-9, -35], [-8, -35], [-8, -34], [7, -35], [8, -35], [7, -34]], _c("#dd8468"), 8.4)
	_dots(o, [[-7, -45], [8, -38], [9, -37], [-10, -38]], _c("#f8f4ea"), 9)                               # flour
	return "village"

static func _aylward(o: Array) -> String:
	# Master Aylward: a black hood, an oxblood gown, eyebrows that have given up
	var black := CharacterArt.mat(_c("#26222a"))
	_shoulders(o, _c("#7a2430"), "cloth", "", 31)
	o.append(CharacterArt.ellipse(0, -41.5, 14.0, 16.5, black, 0.5))
	var skin := _head(o, _c("#e2bd9e"), -39.0, 9.6, 14.0, false)
	o.append(CharacterArt.ellipse(0, -50.0, 11.5, 6.0, black, 2.5, {"clip": [-99, -99, 99, -47.5]}))
	o.append(CharacterArt.box(-6.0, -20, 6.0, -16.5, CharacterArt.mat(_c("#eeeae0")), 1.6))
	for side in [-1, 1]:
		o.append(CharacterArt.line(Vector2(side * 10.5, -32), Vector2(side * 5.0, -22), 1.2, black, 2.4))
	_eyes(o, -41, _c("#4a5a6a"), skin, 4, {"lid": true, "tall": 1})
	_brows(o, -44, _c("#b0aaa0"), 4, -1, true)
	_nose(o, -41, skin, 7)
	_mouth(o, -31, 5, _c("#a07060"), skin, -1)
	_dots(o, [[-7, -36], [-7, -35], [-6, -34], [6, -36], [6, -35], [5, -34], [-5, -39], [4, -39]], skin.ramp[1], 8.3)
	return "chapel_dim"

static func _agnes(o: Array) -> String:
	# Agnes: brown hair coming loose, eleven nights without sleep
	var hair := CharacterArt.mat(_c("#5e3e28"), "hair")
	_shoulders(o, _c("#5f7248"), "cloth", "", 30)
	o.append(CharacterArt.ellipse(0, -41, 13.8, 15.5, hair, 0.5))
	o.append(CharacterArt.taper(0, -40, 13.5, -17, 15.0, hair, 0.6))
	var skin := _head(o, _c("#e4b592"), -39.0, 10.2, 12.8)
	o.append(CharacterArt.ellipse(0, -17.5, 6.0, 3.0, skin, 1.45))
	o.append(CharacterArt.ellipse(-4.5, -49.0, 9.0, 6.5, hair, 2.5, {"clip": [-99, -99, 99, -45.0]}))
	o.append(CharacterArt.ellipse(5.0, -49.0, 8.5, 6.5, hair, 2.5, {"clip": [-99, -99, 99, -45.5]}))
	o.append(CharacterArt.line(Vector2(-10.5, -44), Vector2(-12.5, -20), 4.0, hair, 2.4))
	o.append(CharacterArt.line(Vector2(10.5, -44), Vector2(11.5, -24), 4.0, hair, 2.4, {"tone": -1}))
	o.append(CharacterArt.line(Vector2(3, -46), Vector2(7, -34), 0.9, hair, 2.6))
	_eyes(o, -40, _c("#5a6a3a"), skin, 4, {"lid": true, "tall": 1})
	_dots(o, [[-6, -38], [-5, -38], [-4, -38], [3, -38], [4, -38], [5, -38]], _c("#a5786a"), 8.4)
	_brows(o, -43, _c("#4e3422"), 4, -1)
	_nose(o, -40, skin, 5)
	_mouth(o, -31, 4, _c("#b06a5c"), skin)
	return "chapel_dim"

static func _merchant(o: Array) -> String:
	# The merchant: a red hood, a black beard, good blue wool, one eye on the road
	var red := CharacterArt.mat(_c("#a3342c"))
	var beard := CharacterArt.mat(_c("#241a18"), "hair")
	var gold := CharacterArt.mat(_c("#d9b45a"), "metal")
	_shoulders(o, _c("#2f4a7a"), "cloth", "", 34)
	o.append(CharacterArt.line(Vector2(-15, -14), Vector2(0, -3), 1.8, gold, 1.7))
	o.append(CharacterArt.line(Vector2(15, -14), Vector2(0, -3), 1.8, gold, 1.7))
	o.append(CharacterArt.ellipse(0, -43, 15.5, 17.0, red, 0.5))
	o.append(CharacterArt.taper(0, -28, 12, -14, 21, red, 1.5))
	var skin := _head(o, _c("#b07a54"), -39.0, 10.2, 12.5, false)
	o.append(CharacterArt.ellipse(0, -50.5, 14.5, 7.5, red, 2.5, {"clip": [-99, -99, 99, -46.8]}))
	o.append(CharacterArt.ellipse(9, -57, 7.0, 5.0, red, 2.4))
	o.append(CharacterArt.ellipse(0, -29.5, 8.8, 6.0, beard, 2.3, {"clip": [-99, -33.5, 99, 99]}))
	o.append(CharacterArt.ellipse(0, -34.0, 5.5, 1.6, beard, 2.4))
	_dots(o, [[-2, -32], [-1, -32], [0, -32], [1, -32]], _c("#8a4a3c"), 9)
	_eyes(o, -41, _c("#3a2418"), skin, 4, {"lid": true})
	_brows(o, -44, _c("#241a18"), 4, 0, true)
	_nose(o, -41, skin, 6)
	return "village"

static func _corwin(o: Array) -> String:
	# Corwin the tollkeeper: grey and courteous, with a light under his skin he never asked for
	var grey := CharacterArt.mat(_c("#8c867a"), "hair")
	var beard := CharacterArt.mat(_c("#9a9488"), "hair")
	_shoulders(o, _c("#2f5a52"), "cloth", "", 33)
	o.append(CharacterArt.ellipse(0, -42.5, 12.8, 14.0, grey, 0.5))
	var skin := _head(o, _c("#c9a080"), -39.0, 10.4, 13.0)
	o.append(CharacterArt.ellipse(0, -50.0, 12.0, 6.5, grey, 2.5, {"clip": [-99, -99, 99, -47.5]}))
	for side in [-1, 1]:
		o.append(CharacterArt.ellipse(side * 10.2, -41.0, 2.4, 6.0, grey, 2.3))
	o.append(CharacterArt.ellipse(0, -28.5, 10.0, 9.0, beard, 2.3, {"clip": [-99, -34.5, 99, 99]}))
	o.append(CharacterArt.ellipse(0, -34.2, 6.0, 1.8, beard, 2.4))
	_dots(o, [[-2, -32], [-1, -32], [0, -32], [1, -32]], _c("#7a4a40"), 9)
	_eyes(o, -41, _c("#c98a2c"), skin, 4, {"lid": true})
	_dots(o, [[-6, -39], [-5, -39], [-4, -39], [3, -39], [4, -39], [5, -39], [-8, -40], [7, -40]], skin.ramp[0], 8.4)
	_brows(o, -44, _c("#a8a296"), 4, -1, true)
	_nose(o, -41, skin, 6)
	o.append(CharacterArt.halo(0, -14, 13, Color(1.0, 0.78, 0.35), 0.4))
	return "chapel_warm"

static func _linnet(o: Array) -> String:
	# Linnet: nine years old, fair, very pale, very patient
	var hair := CharacterArt.mat(_c("#c99a4e"), "hair")
	_shoulders(o, _c("#e6e0d0"), "cloth", "", 25)
	o.append(CharacterArt.ellipse(0, -41, 13.8, 15.0, hair, 0.5))
	o.append(CharacterArt.taper(0, -40, 13.5, -18, 14.5, hair, 0.6))
	var skin := _head(o, _c("#ecd2b6"), -38.0, 11.2, 11.8)
	o.append(CharacterArt.ellipse(0, -17.5, 5.0, 2.6, skin, 1.45))
	o.append(CharacterArt.ellipse(0, -48.0, 12.8, 7.5, hair, 2.5, {"clip": [-99, -99, 99, -43.5]}))
	for side in [-1, 1]:
		o.append(CharacterArt.line(Vector2(side * 11.5, -44), Vector2(side * 12.5, -18), 4.0, hair, 2.4))
	_eyes(o, -39, _c("#6a86a8"), skin, 5, {"tall": 3})
	_dots(o, [[-7, -35], [-6, -35], [-5, -35], [4, -35], [5, -35], [6, -35]], _c("#b09a9a"), 8.4)
	_brows(o, -42, _c("#a87c3c"), 5, -1)
	_nose(o, -39, skin, 4)
	_dots(o, [[-1, -30], [0, -30]], _c("#a87870"), 9)
	_dots(o, [[-1, -29], [0, -29]], _c("#d0a098"), 9)
	return "chapel_warm"

static func _stranger(o: Array) -> String:
	_shoulders(o, _c("#5a5a5a"))
	var hair := CharacterArt.mat(_c("#4a3226"), "hair")
	o.append(CharacterArt.ellipse(0, -43, 12.5, 13.0, hair, 0.5))
	var skin := _head(o, _c("#d9a27e"))
	o.append(CharacterArt.ellipse(0, -49.5, 12.0, 7.0, hair, 2.5, {"clip": [-99, -99, 99, -46.5]}))
	_eyes(o, -41, _c("#2a1d1a"), skin, 4)
	_brows(o, -44, _c("#4a3226"), 4)
	_nose(o, -41, skin, 5)
	_mouth(o, -32, 5, _c("#9a5a4a"), skin)
	return "plain"

# --- Backdrops -----------------------------------------------------------------

static func _scene(id: String) -> Dictionary:
	match id:
		"road":
			return {"top": _c("#3a4a6a"), "bottom": _c("#141820"), "light": _c("#e0a060"), "lp": Vector2(66, 16),
				"lr": 46.0, "rim": _c("#f0b878"), "rim_side": 1, "motif": "trees", "far": _c("#1c2430")}
		"chapel_warm":
			return {"top": _c("#3a2818"), "bottom": _c("#100a08"), "light": _c("#f2c46b"), "lp": Vector2(60, 26),
				"lr": 40.0, "rim": _c("#ffd890"), "rim_side": 1, "motif": "window", "far": _c("#22160e")}
		"chapel_dim":
			return {"top": _c("#2a2a2c"), "bottom": _c("#0c0c0e"), "light": _c("#8aa0c0"), "lp": Vector2(12, 22),
				"lr": 34.0, "rim": _c("#a8b8d0"), "rim_side": -1, "motif": "window", "far": _c("#18181c")}
		"village":
			return {"top": _c("#6a8090"), "bottom": _c("#263020"), "light": _c("#e8dcb0"), "lp": Vector2(14, 8),
				"lr": 44.0, "rim": _c("#f4ead0"), "rim_side": -1, "motif": "village", "far": _c("#3a4448")}
		"graves":
			return {"top": _c("#5a5c62"), "bottom": _c("#1a1a1c"), "light": _c("#c8c8c0"), "lp": Vector2(56, 6),
				"lr": 40.0, "rim": _c("#d0d0c8"), "rim_side": 1, "motif": "graves", "far": _c("#2a2a2e")}
		"forest":
			return {"top": _c("#30402c"), "bottom": _c("#0e120c"), "light": _c("#e08040"), "lp": Vector2(8, 60),
				"lr": 40.0, "rim": _c("#f0a060"), "rim_side": -1, "motif": "trees", "far": _c("#141c12")}
		"river":
			return {"top": _c("#7a98a8"), "bottom": _c("#22343c"), "light": _c("#e8e4c8"), "lp": Vector2(60, 10),
				"lr": 46.0, "rim": _c("#f0ecd4"), "rim_side": 1, "motif": "trees", "far": _c("#34505a")}
		"infernal":
			return {"top": _c("#4a0a0c"), "bottom": _c("#080204"), "light": _c("#ff4a20"), "lp": Vector2(37, 74),
				"lr": 50.0, "rim": _c("#ff6a3a"), "rim_side": 0, "motif": "embers", "far": _c("#1a0406")}
	return {"top": _c("#33363e"), "bottom": _c("#101114"), "light": _c("#c0c0c0"), "lp": Vector2(20, 10),
		"lr": 36.0, "rim": _c("#d0d0d0"), "rim_side": -1, "motif": "", "far": _c("#202228")}

static func _dither(x: int, y: int) -> float:
	return (BAYER[(y % 4) * 4 + (x % 4)] + 0.5) / 16.0

## Snap t to one of `levels` steps, dithering between neighbors
static func _quant(t: float, levels: int, x: int, y: int) -> float:
	var v: float = clamp(t, 0.0, 1.0) * (levels - 1)
	var base := floorf(v)
	if v - base > _dither(x, y):
		base += 1.0
	return base / float(levels - 1)

static func _backdrop(sc: Dictionary) -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var top: Color = sc.top
	var bottom: Color = sc.bottom
	var light: Color = sc.light
	var lp: Vector2 = sc.lp
	var lr: float = sc.lr
	for y in SIZE:
		for x in SIZE:
			var c := top.lerp(bottom, _quant(y / float(SIZE - 1), 9, x, y))
			var d := Vector2(x, y).distance_to(lp) / lr
			var g := _quant(clamp(1.0 - d, 0.0, 1.0), 6, x, y)
			c = c.lerp(light, g * 0.3)
			img.set_pixel(x, y, c)
	_motif(img, sc)
	return img

static func _motif(img: Image, sc: Dictionary) -> void:
	var far: Color = sc.far
	var bottom: Color = sc.bottom
	var light: Color = sc.light
	var top: Color = sc.top
	match String(sc.motif):
		"trees":
			# A ragged treeline with a few pines against the sky
			for x in SIZE:
				var h := 30 + int(4.0 * sin(x * 0.31) + 3.0 * sin(x * 0.83 + 1.3)) + (CharacterArt._h(x / 3, 7) % 3)
				for y in range(SIZE - h, SIZE):
					img.set_pixel(x, y, far.lerp(bottom, _quant((y - (SIZE - h)) / float(h), 3, x, y) * 0.6))
			for t in [[6, 46], [20, 52], [52, 48], [66, 54]]:
				var tip: int = SIZE - t[1]
				for y in range(tip, tip + 26):
					var w := int((y - tip) * 0.38)
					for x in range(t[0] - w, t[0] + w + 1):
						if x >= 0 and x < SIZE:
							img.set_pixel(x, y, far.darkened(0.15))
		"window":
			# Stone courses, and an arched window whose light falls across them
			for y in SIZE:
				var off := 0 if (y / 6) % 2 == 0 else 5
				for x in SIZE:
					if y % 6 == 0 or (x + off) % 10 == 0:
						img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.14))
			var lp: Vector2 = sc.lp
			var wx: int = int(lp.x) - 6
			var wy: int = int(lp.y) - 14
			var glass: Color = light.lerp(top, 0.3)
			for y in range(wy, wy + 28):
				for x in range(wx, wx + 12):
					if x < 0 or x >= SIZE or y < 0 or y >= SIZE:
						continue
					if y < wy + 6 and Vector2(x + 0.5 - (wx + 6.0), y + 0.5 - (wy + 6.0)).length() > 6.0:
						continue
					var mull := x == wx + 5 or x == wx + 6 or y == wy + 14
					var c := far if mull else glass.lerp(light, _quant(1.0 - (y - wy) / 28.0, 3, x, y) * 0.5)
					img.set_pixel(x, y, c)
		"village":
			# Rooftops and a chimney against a pale sky
			for r in [[-4, 46, 24], [16, 40, 22], [46, 44, 28], [62, 38, 18]]:
				var peak: int = r[1]
				var half: int = r[2] / 2
				for x in range(r[0], r[0] + r[2]):
					if x < 0 or x >= SIZE:
						continue
					var ry: int = peak + abs(x - (r[0] + half)) * 2 / 3
					for y in range(ry, SIZE):
						img.set_pixel(x, y, far.lerp(bottom, _quant((y - ry) / 30.0, 3, x, y) * 0.7))
			for y in range(30, 42):
				for x in range(54, 58):
					img.set_pixel(x, y, far.darkened(0.1))
		"graves":
			# A low hill of crosses under an overcast sky
			for x in SIZE:
				var h := 22 + int(3.0 * sin(x * 0.09 + 0.6))
				for y in range(SIZE - h, SIZE):
					img.set_pixel(x, y, far.lerp(bottom, _quant((y - (SIZE - h)) / float(h), 3, x, y) * 0.6))
			for cr in [[8, 52], [26, 49], [52, 50], [67, 53]]:
				for y in range(cr[1] - 9, cr[1] + 1):
					img.set_pixel(cr[0], y, far.darkened(0.25))
				for x in range(cr[0] - 3, cr[0] + 4):
					img.set_pixel(x, cr[1] - 6, far.darkened(0.25))
		"embers":
			for i in 26:
				var x := CharacterArt._h(i, 3) % SIZE
				var y := CharacterArt._h(i, 9) % SIZE
				var e: Color = light.lerp(Color(1, 0.85, 0.4), (CharacterArt._h(i, 5) % 100) / 100.0)
				img.set_pixel(x, y, e.lerp(top, y / float(SIZE) * 0.2))

## Light the figure's edge on the side the backdrop light comes from
static func _rim_light(fig: Image, sc: Dictionary) -> void:
	var side: int = sc.rim_side
	var rim: Color = sc.rim
	var dirs: Array = [Vector2i(-1, 0), Vector2i(1, 0)] if side == 0 else [Vector2i(side, 0)]
	var lit: Array = []
	for y in SIZE:
		for x in SIZE:
			if fig.get_pixel(x, y).a < 1.0:
				continue
			# The figure's outline is the solid ring next to empty space; light the
			# pixel just inside it.
			for d in dirs:
				var nx: int = x + d.x * 2
				var ny: int = y + d.y * 2
				if nx < 0 or nx >= SIZE or fig.get_pixel(nx, ny).a == 0.0:
					if nx >= 0 and nx < SIZE:
						lit.append(Vector2i(x, y))
						break
	for p in lit:
		var c := fig.get_pixelv(p)
		var strength := 0.42
		if side == 0:
			strength = 0.4 * clamp((p.y - 20) / 54.0, 0.0, 1.0)   # the glow rises from below
		fig.set_pixelv(p, c.lerp(rim, strength))

static func _vignette(img: Image) -> void:
	var center := Vector2(SIZE / 2.0, SIZE / 2.0 - 4)
	for y in SIZE:
		for x in SIZE:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(center) / (SIZE * 0.62)
			var t := _quant(clamp((d - 0.62) / 0.4, 0.0, 1.0), 4, x, y)
			if t > 0.0:
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(Color(0.02, 0.01, 0.03), t * 0.55))
