class_name Figure3D
extends Node3D

## A clash fighter in 3D: BattleFigure's jointed body built from low-poly capsules,
## spheres and cones, dressed from the same CharacterDesigns config as its sprite,
## and posed by the same key poses (BattleFigure._sequences). The 2D figure steps
## from pose to pose; this one blends between them.
##
## The body is laid out as BattleFigure.joints() gives it: side-on, facing +X, feet at
## y = 0, one art pixel = S metres. "Near" limbs sit toward +Z (the clash camera's
## side) for the party; enemies are turned round and mirrored so their weapon arm
## faces the camera too.
##
## Placement along the fight's line mirrors ClashScene.Fighter: `t` 0 is the party's
## mark, 1 the enemy's; `lift` raises it off the ground (hops), in metres.

signal anim_done

const S := 0.017                  # metres per art pixel: a figure stands about 1.7 m
const FLASH := Color(1.0, 0.98, 0.92)
const LAT_ARM := 11.0             # art pixels from the spine to a shoulder
const LAT_LEG := 4.5
const HEAD := 0.84                # the head and face, scaled down from the sprite's for adult proportions

## Torso shapes, hips (t 0) to shoulders (t 1): [t, depth, width] in art pixels
const TORSO_MAN := [[0.0, 6.6, 8.6], [0.12, 7.3, 10.0], [0.32, 6.7, 9.1], [0.52, 7.1, 9.7],
	[0.7, 8.1, 11.0], [0.86, 7.6, 11.8], [1.0, 5.4, 10.2]]
const TORSO_WOMAN := [[0.0, 6.8, 9.0], [0.13, 7.5, 10.6], [0.36, 5.9, 7.5], [0.55, 6.3, 8.0],
	[0.7, 7.9, 8.8], [0.86, 6.6, 9.2], [1.0, 4.8, 8.2]]

var cfg: Dictionary
var style: String
var dir: float = 1.0              # +1 faces +X (the party), -1 faces -X
var team: Color = Color.WHITE
var t: float = 0.0:
	set(v):
		t = v
		_place()
var home_t: float = 0.0
var lift: float = 0.0:
	set(v):
		lift = v
		_place()
var length: float = 4.4           # metres from the party's mark to the enemy's
var _a := Vector3.ZERO
var _b := Vector3.ZERO

var _side: float = 1.0            # mirrors lateral offsets for enemies
var _wide: float = 1.0
var _parts: Dictionary = {}       # name -> MeshInstance3D
var _weapon: Node3D
var _mats: Array[StandardMaterial3D] = []    # flashed and faded
var _glow_mats: Array[StandardMaterial3D] = []
var _lights: Array[OmniLight3D] = []
var _mat_cache: Dictionary = {}

# Animation
var _seqs: Dictionary
var _frames: Array = []           # [[pose, secs], ...]
var _i: int = 0
var _left: float = 0.0
var _looping: bool = true
var _playing: bool = false
var _then: String = ""
var _from: Dictionary
var _to: Dictionary
var _blend: float = 0.0
var _blend_len: float = 0.1
var _shown: Dictionary
var _current: String = ""

static var _outline: ShaderMaterial
static var _patterns: Dictionary = {}

## The figure for a design: an animated model if it has a "rig", else the code-built one
static func make(c: Dictionary) -> Figure3D:
	if c.has("rig"):
		return RiggedFigure3D.new()
	return Figure3D.new()

func setup(c: Dictionary, facing: float) -> void:
	cfg = c
	dir = facing
	_side = 1.0 if facing > 0 else -1.0
	rotation.y = 0.0 if facing > 0 else PI
	style = BattleFigure.style_of(c)
	_wide = 0.86 if c.get("thin", false) else 1.0
	_seqs = BattleFigure._sequences(style)
	_build()
	_shown = BattleFigure._with(BattleFigure.BASE, _seqs.idle[0][0])
	_apply(_shown)
	loop("idle")
	_left = randf() * _left       # so two idle figures don't breathe in step

func line(a: Vector3, b: Vector3) -> void:
	_a = a
	_b = b
	length = a.distance_to(b)
	_place()

func _place() -> void:
	position = _a.lerp(_b, t) + Vector3.UP * lift

## Where the figure's chest is, in world space (popups and slashes aim here)
func chest() -> Vector3:
	return global_position + Vector3.UP * 1.12

## Turn to run back to the mark (true), or face the fight again
func turn_back(back: bool) -> void:
	var face := 0.0 if dir > 0 else PI
	create_tween().tween_property(self, "rotation:y", face + (PI if back else 0.0), 0.1)

# --- Animation (the same API as ClashScene.Fighter) ---------------------------

func loop(name: String) -> void:
	_start(name, true)

## Play `name` once and wait for it, then loop `then` ("" holds the last pose)
func play(name: String, then: String = "idle") -> void:
	_start(name, false)
	_then = then
	await anim_done

func finish() -> void:
	if _playing:
		await anim_done

func _start(name: String, looping: bool) -> void:
	_current = name
	_frames = _seqs[name]
	_i = 0
	_looping = looping
	_playing = not looping
	_left = _frames[0][1]
	_go_to(0)

func _go_to(i: int) -> void:
	_from = _shown
	_to = BattleFigure._with(BattleFigure.BASE, _frames[i][0])
	_blend = 0.0
	var secs: float = _frames[i][1]
	# Loops (idle, run) flow through their whole step; one-shots snap to the pose
	_blend_len = secs if _looping else minf(secs, 0.09)

func _process(delta: float) -> void:
	if _frames.is_empty():
		return
	_blend = minf(_blend + delta, _blend_len)
	var k := _blend / _blend_len if _blend_len > 0.0 else 1.0
	_shown = BattleFigure._lerp_pose(_from, _to, smoothstep(0.0, 1.0, k))
	_apply(_shown)
	_left -= delta
	while _left <= 0.0:
		if _i + 1 < _frames.size():
			_i += 1
		elif _looping:
			_i = 0
		else:
			_frames = []
			_playing = false
			if _then != "":
				loop(_then)
			anim_done.emit()
			return
		_left += _frames[_i][1]
		_go_to(_i)

# --- Flash and fade -----------------------------------------------------------

func set_flash(v: float) -> void:
	for m in _mats:
		m.emission = FLASH * v

## Fade the whole figure out (it loses its outline as it goes)
func set_fade(a: float) -> void:
	for m in _mats + _glow_mats:
		if m.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.next_pass = null
		m.albedo_color.a = a
	for l in _lights:
		l.light_energy = l.get_meta("energy") * a

## Swap the ink outline for another (Map3D's thicker one reads at the map's distance)
func use_outline(ink: Material) -> void:
	for m in _mat_cache.values():
		if m.next_pass == _outline:
			m.next_pass = ink

## Where a held staff's orb (or relic) glows, in world space; over the head if none
func glow_point() -> Vector3:
	for key in ["orb_light", "relic_light"]:
		if _parts.has(key):
			return (_parts[key] as Node3D).global_position
	return chest() + Vector3.UP * 0.7

func has_anim(name: String) -> bool:
	return _seqs.has(name)

## The animation running now ("" once a one-shot has ended and holds)
func current() -> String:
	return _current

# --- Building -----------------------------------------------------------------

func _build() -> void:
	var c := cfg
	var s: float = 1.06 if c.get("tall", false) else 1.0
	var w := _wide
	var skin := _mat(c.get("skin", Color("#d9a27e")), "skin")
	var hands := _mat(c.get("hands", c.get("skin", Color("#d9a27e"))), "skin" if c.get("hands") == c.get("skin") else "leather")
	var top := _mat(c.get("top", Color("#6a6a6a")), c.get("top_kind", "cloth"), c.get("top_pattern", ""))
	var sleeve := _mat(c.get("sleeve", c.get("top", Color("#6a6a6a"))), c.get("sleeve_kind", "cloth"), c.get("sleeve_pattern", ""))
	var hose := _mat(c.get("hose", Color("#4a4236")), c.get("hose_kind", "cloth"))
	var boots := _mat(c.get("boots", Color("#3a2a1c")), "leather")

	var woman: bool = c.get("build", "") == "woman"
	var lw := 0.92 if woman else w        # limbs: a woman's are slighter
	for side in ["f", "n"]:
		_loft("thigh_" + side, BattleFigure.THIGH * s, _scaled([[0.0, 6.0, 6.2], [0.35, 5.5, 5.6], [0.8, 4.3, 4.3], [1.0, 3.9, 3.9]], lw), hose)
		_loft("shin_" + side, BattleFigure.SHIN * s, _scaled([[0.0, 3.8, 3.8], [0.25, 4.4, 4.0], [0.7, 3.1, 3.0], [1.0, 2.6, 2.6]], lw), hose)
		_loft("boot_" + side, BattleFigure.SHIN * s * 0.55, _scaled([[0.0, 4.6, 4.5], [0.5, 3.8, 3.7], [1.0, 3.4, 3.3]], lw), boots)
		_loft("foot_" + side, 8.5, [[0.0, 2.6, 2.6], [0.4, 2.4, 2.9], [1.0, 1.6, 2.6]], boots, Vector3(1.0, 1.0, 1.0))
		_sphere("shoulder_" + side, 4.9 * lw, sleeve, Vector3(1.0, 0.92, 1.05))
		_loft("upper_" + side, BattleFigure.UPPER_ARM * s, _scaled([[0.0, 4.3, 4.3], [0.3, 4.2, 4.1], [1.0, 3.1, 3.1]], lw), sleeve)
		_loft("fore_" + side, BattleFigure.FOREARM * s, _scaled([[0.0, 3.4, 3.5], [0.25, 3.6, 3.7], [1.0, 2.4, 2.6]], lw), sleeve)
		_loft("hand_" + side, 6.0, [[0.0, 2.0, 1.4], [0.5, 2.6, 1.5], [1.0, 2.0, 1.1]], hands)
		_capsule("thumb_" + side, 0.9, 2.8, hands)
		if c.get("reach", false) or c.get("hunch", false):
			for i in 3:
				_capsule("claw_%s%d" % [side, i], 0.9, 4.5, hands)

	# The trunk: one shaped piece, hips to shoulders
	var trunk: Array = TORSO_WOMAN if woman else _scaled(TORSO_MAN, w, true)
	var trunk_len := BattleFigure.TORSO * s + 4.5
	_loft("torso", trunk_len, trunk, top)
	_capsule("neck", 3.3, 6.0, skin, Vector3(1.0, 1.0, 0.9))
	if c.has("skirt"):
		_cone("skirt", 9.0 * w, 13.0 * w, 40.0 * s, _mat(c.skirt))
	if c.has("over"):
		var over := _mat(c.over)
		_loft("over", trunk_len - 3.0, _grown(trunk, 0.8), over)
		_cone("over_skirt", 9.4 * w, 11.5 * w, 20.0 * s, over)
		if c.has("over_trim"):
			_cone("over_trim", 7.2 * w, 7.2 * w, 2.4, _mat(c.over_trim, "metal"))
	if c.has("belt"):
		_cone("belt", 7.9, 7.9, 3.0, _mat(c.belt, "leather"))
		if c.has("buckle"):
			_sphere("buckle", 1.5, _mat(c.buckle, "metal"))
	if c.has("sash"):
		_cone("sash", 7.8, 7.8, 3.0, _mat(c.sash))
	if c.has("collar"):
		_cone("collar", 4.4, 5.0, 3.0, _mat(c.collar))
	if c.has("apron"):
		_capsule("apron", 4.0, 20.0, _mat(c.apron, c.get("apron_kind", "cloth")), Vector3(1, 1, 2.2))

	# The head: an egg, longer than it is wide, with a jaw, ears and a modest face
	var h := HEAD
	var head_kind: String = c.get("head", "")
	var covered := ["hood", "coif", "wimple"].has(head_kind)
	if covered:
		var hm := _mat(c.get(head_kind, Color("#5c3a24")), "metal" if head_kind == "coif" else "cloth",
			"mail" if head_kind == "coif" else "")
		_sphere("hood", 9.0 * h, hm, Vector3(1.0, 1.04, 0.92))
		_sphere("drape", 8.0 * h, hm, Vector3(1.1, 0.55, 1.35))
		_sphere("face", 6.4 * h, skin, Vector3(1.0, 1.1, 0.85))
	else:
		_sphere("head", 7.6 * h, skin, Vector3(1.0, 1.08, 0.82))
		for e in ["ear_n", "ear_f"]:
			_sphere(e, 1.7 * h, skin, Vector3(0.8, 1.35, 0.5))
	_sphere("jaw", 5.0 * h, skin, Vector3(1.0, 0.8, 0.92 if not c.get("build", "") == "woman" else 0.84))
	var bare := _mat(c.get("skin", Color("#d9a27e")), "skin", "", false)
	_sphere("nose", 1.1 * h, bare, Vector3(1.0, 1.5, 0.8))
	_sphere("mouth", 0.55 * h, _mat((c.get("skin", Color("#d9a27e")) as Color).darkened(0.3), "skin", "", false), Vector3(0.45, 0.32, 2.6))
	var hair_kind: String = c.get("hair", "")
	if not covered and hair_kind != "":
		var hm := _mat(c.get("hair_c", Color("#4a3226")), "hair")
		if hair_kind == "tonsure":
			_sphere("hair", 7.9 * h, hm, Vector3(1.0, 0.5, 0.86))
		else:
			_sphere("hair", 7.9 * h, hm, Vector3(0.95, 0.95, 0.9))
			if hair_kind == "messy":
				for i in 3:
					_sphere("tuft%d" % i, 2.0 * h, hm)
			if hair_kind == "long":
				_capsule("long_hair", 4.4 * h, 18.0, hm, Vector3(0.9, 1, 1.6))
				if c.has("hair_streak"):
					_capsule("streak", 1.3 * h, 16.0, _mat(c.hair_streak, "hair"))
	if head_kind == "cap":
		_sphere("cap", 8.2 * h, _mat(c.get("cap", Color("#5a4a36"))), Vector3(1, 0.55, 0.9))
	if c.has("beard"):
		var bm := _mat(c.beard, "hair")
		_sphere("beard", 4.4 * h, bm, Vector3(1, 0.9, 1.0))
		_sphere("jaw_n", 3.0 * h, bm)
		_sphere("jaw_f", 3.0 * h, bm)
	var eye_c: Color = c.get("eye", Color("#2a1d1a"))
	var glow: bool = c.get("glow_eyes", false) or c.get("candle_eyes", false)
	var eye := _mat(eye_c, "glow" if glow else "cloth", "", false)
	var white := _mat(Color("#e2d8cc"), "cloth", "", false)
	for e in ["eye_n", "eye_f"]:
		if c.get("sockets", false):
			_sphere(e + "_socket", 1.6 * h, _mat(Color("#2a2a26"), "cloth", "", false))
		elif not glow:
			_sphere(e + "_white", 0.85 * h, white, Vector3(0.5, 0.55, 1.4))
		_sphere(e, 0.5 * h, eye)
	var brow := _mat(c.get("brow", Color("#4a3226")), "hair", "", false)
	_sphere("brow_n", 0.8 * h, brow, Vector3(0.6, 0.38, 2.2))
	_sphere("brow_f", 0.8 * h, brow, Vector3(0.6, 0.38, 2.2))
	if glow:
		_light("eyes", eye_c, 0.6, 0.9)

	_weapon = Node3D.new()
	add_child(_weapon)
	_build_weapon()

## Pose the body: every part is placed from BattleFigure.joints()
func _apply(p: Dictionary) -> void:
	var c := cfg
	var j := BattleFigure.joints(c, p)
	var up: Vector2 = j.up
	var across: Vector2 = j.across
	var hip: Vector2 = j.hip
	var sh: Vector2 = j.shoulder
	# Wider apart than the 2D figure's, which only has to read as side-on
	var la := LAT_ARM
	var ll := LAT_LEG

	for side in ["n", "f"]:
		var lat := 1.0 if side == "n" else -1.0
		var l: Dictionary = j.legs[side]
		_seg("thigh_" + side, l.hip, l.knee, ll * lat)
		_seg("shin_" + side, l.knee, l.ankle, ll * lat)
		_seg("boot_" + side, (l.knee as Vector2).lerp(l.ankle, 0.45), l.ankle, ll * lat)
		_seg("foot_" + side, l.ankle + Vector2(-2.0, 0.8), l.ankle + Vector2(6.5, 1.8), ll * lat, 1.0, true)
		var a: Dictionary = j.arms[side]
		_at("shoulder_" + side, a.root + Vector2(0, 1), la * lat)
		_seg("upper_" + side, a.root, a.elbow, la * lat)
		_seg("fore_" + side, a.elbow, a.hand, la * lat)
		var fd: Vector2 = ((a.hand as Vector2) - (a.elbow as Vector2)).normalized()
		_seg("hand_" + side, a.hand - fd * 1.5, a.hand + fd * 4.5, la * lat)
		_seg("thumb_" + side, a.hand - fd * 1.0, a.hand + fd * 2.0 + Vector2(-fd.y, fd.x) * 2.0, la * lat + 1.2)
		if _parts.has("claw_%s0" % side):
			var d: Vector2 = (a.hand - a.elbow).normalized()
			for i in 3:
				_seg("claw_%s%d" % [side, i], a.hand, a.hand + d.rotated((i - 1) * 0.45) * 4.5, la * lat + (i - 1) * 1.2)

	var thighs: Vector2 = (j.legs.n.knee + j.legs.f.knee) / 2.0
	var ankles: Vector2 = (j.legs.n.ankle + j.legs.f.ankle) / 2.0
	var hc: Vector2 = (j.head as Vector2) - (j.head_up as Vector2) * 8.5 * (1.0 - HEAD)
	_seg("torso", hip - up * 3.0, sh + up * 1.5, 0.0)
	_seg("neck", sh - up * 2.0, hc - (j.head_up as Vector2) * 3.5, 0.0)
	_seg("skirt", hip + up * 2.0, ankles + Vector2(0, -3), 0.0, 1.25)
	_seg("over", hip - up * 2.0, sh - up * 0.5, 0.0)
	_seg("over_skirt", hip + up * 4.0, hip.lerp(thighs, 0.85), 0.0, 1.3)
	_seg("over_trim", sh - up * 3.0, sh - up * 0.5, 0.0, 1.55)
	_seg("belt", hip + up * 1.5, hip + up * 4.5, 0.0, 1.33)
	_at("buckle", hip + up * 3.0 + across * 7.9, 0.0)
	_seg("sash", hip + up * 2.5, hip + up * 5.5, 0.0, 1.33)
	_seg("collar", sh - up * 0.5, sh + up * 2.0, 0.0, 1.1)
	_seg("apron", hip + up * 10.0 + across * 6.0, hip.lerp(thighs, 0.9) + across * 7.0, 0.0)

	# The head, by points on it: `at(f, u)` is f forward and u up from its centre,
	# in the sprite's head units (scaled by HEAD)
	var hu: Vector2 = j.head_up
	var fwd := Vector2(-hu.y, hu.x)
	var h := HEAD
	var at := func(f: float, u: float) -> Vector2: return hc + (fwd * f + hu * u) * h
	_at("head", hc, 0.0, hu)
	_at("hood", at.call(-2.6, 1.0), 0.0, hu)
	_at("drape", at.call(-3.0, -8.0), 0.0, hu)
	_at("face", at.call(2.4, -0.6), 0.0, hu)
	_at("ear_n", at.call(-0.6, -0.2), 6.1 * h, hu)
	_at("ear_f", at.call(-0.6, -0.2), -6.1 * h, hu)
	_at("jaw", at.call(1.9, -3.6), 0.0, hu)
	var faced := _parts.has("face")
	# How far forward the face's surface is, `lat` to the side and `u` up (head units)
	var surf := func(lat: float, u: float) -> float:
		if faced:
			return 2.4 + 6.4 * sqrt(maxf(1.0 - pow(lat / (6.4 * 0.85), 2) - pow((u + 0.6) / (6.4 * 1.1), 2), 0.0))
		return 7.6 * sqrt(maxf(1.0 - pow(lat / (7.6 * 0.82), 2) - pow(u / (7.6 * 1.08), 2), 0.0))
	_at("nose", at.call(surf.call(0.0, -0.9) + 0.45, -0.9), 0.0, hu)
	_at("mouth", at.call(1.9 + 5.0 * 0.98 - 0.15, -3.9), 0.0, hu)
	if cfg.get("hair", "") == "tonsure":
		_at("hair", at.call(-1.2, -0.5), 0.0, hu)
	else:
		_at("hair", at.call(-2.2, 2.4), 0.0, hu)
	for i in 3:
		_at("tuft%d" % i, at.call(-5.0 + i * 3.5, 8.0), 0.0)
	_seg("long_hair", at.call(-4.6, 1.0), sh - across * 5.0 - up * 9.0, 0.0)
	_seg("streak", at.call(-5.8, 2.0), sh - across * 6.0 - up * 7.0, 3.0 * h)
	_at("cap", at.call(-1.0, 4.6), 0.0, hu)
	_at("beard", at.call(3.6, -5.2), 0.0, hu)
	_at("jaw_n", at.call(0.8, -3.4), 3.2 * h)
	_at("jaw_f", at.call(0.8, -3.4), -3.2 * h)
	for e in [["n", 2.3], ["f", -2.3]]:
		var lat: float = e[1]
		var eye_x: float = surf.call(lat, 1.0)
		_at("eye_%s" % e[0], at.call(eye_x - 0.3, 1.0), lat * h, hu)
		_at("eye_%s_white" % e[0], at.call(eye_x - 0.35, 1.0), lat * h, hu)
		_at("eye_%s_socket" % e[0], at.call(eye_x - 1.0, 1.0), lat * h, hu)
		_at("brow_%s" % e[0], at.call(surf.call(lat, 2.4) - 0.05, 2.4), lat * h, hu)
	if _parts.has("eyes_light"):
		(_parts.eyes_light as Node3D).position = _p3(at.call(9.0, 1.0), 0.0)

	# The weapon in the near hand, pointing along w (0 forward, -90 up)
	_weapon.position = _p3(j.arms.n.hand, LAT_ARM + 1.5)
	_weapon.basis = Basis(Vector3(0, 0, 1), -deg_to_rad(p.w))
	if _parts.has("bolt"):
		(_parts.bolt as Node3D).visible = p.draw > 0.5

## Art pixels (side-on, y down) and a lateral offset to the figure's own space
func _p3(v: Vector2, lat: float) -> Vector3:
	return Vector3(v.x * S, -v.y * S, lat * S * _side)

func _at(name: String, v: Vector2, lat: float, up = null) -> void:
	if not _parts.has(name):
		return
	var mi: Node3D = _parts[name]
	mi.position = _p3(v, lat)
	if up != null:
		mi.basis = Basis(Vector3(0, 0, 1), atan2((up as Vector2).x, -(up as Vector2).y) * -1.0) * mi.get_meta("shape")
	else:
		mi.basis = mi.get_meta("shape")

## Stand a part (built along +Y) between two points; `breadth` widens it across
func _seg(name: String, a: Vector2, b: Vector2, lat: float, breadth: float = 1.0, _flat: bool = false) -> void:
	if not _parts.has(name):
		return
	var mi: Node3D = _parts[name]
	var a3 := _p3(a, lat)
	var b3 := _p3(b, lat)
	mi.position = (a3 + b3) / 2.0
	var d := b3 - a3
	var y := d.normalized() if d.length() > 0.0001 else Vector3.UP
	var x := y.cross(Vector3(0, 0, 1)).normalized()
	if x.length() < 0.5:
		x = Vector3(1, 0, 0)
	var z := x.cross(y)
	mi.basis = Basis(x, y, z) * mi.get_meta("shape") * Basis.from_scale(Vector3(1, 1, breadth))

# --- Parts --------------------------------------------------------------------

func _add(name: String, mesh: Mesh, mat: Material, shape: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.set_meta("shape", Basis.from_scale(shape))
	add_child(mi)
	_parts[name] = mi
	return mi

func _capsule(name: String, r: float, len: float, mat: Material, shape: Vector3 = Vector3.ONE) -> void:
	var m := CapsuleMesh.new()
	m.radius = r * S
	m.height = maxf(len + r * 2.0, r * 2.01) * S
	m.radial_segments = 24
	m.rings = 8
	_add(name, m, mat, shape)

## A limb or trunk lofted through elliptical rings and capped round at both ends, built
## along +Y like a capsule: `prof` is [t, depth, width] in art pixels, t 0 at the first
## point _seg() gives it and 1 at the second. Smoothed between the given rings.
func _loft(name: String, len: float, prof: Array, mat: Material, shape: Vector3 = Vector3.ONE) -> void:
	var rings: Array = []         # [y, depth, width]
	const CAP := 5
	var p0: Array = prof[0]
	var p1: Array = prof[prof.size() - 1]
	for i in range(CAP, 0, -1):
		var a := PI / 2.0 * i / CAP
		rings.append([-len / 2.0 - minf(p0[1], p0[2]) * 0.8 * sin(a), p0[1] * cos(a), p0[2] * cos(a)])
	for i in prof.size() - 1:
		var pa: Array = prof[maxi(i - 1, 0)]
		var pb: Array = prof[i]
		var pc: Array = prof[i + 1]
		var pd: Array = prof[mini(i + 2, prof.size() - 1)]
		for k in 4:
			var u := k / 4.0
			var t := _cr(pa[0], pb[0], pc[0], pd[0], u)
			rings.append([-len / 2.0 + len * t, _cr(pa[1], pb[1], pc[1], pd[1], u), _cr(pa[2], pb[2], pc[2], pd[2], u)])
	rings.append([len / 2.0, p1[1], p1[2]])
	for i in range(1, CAP + 1):
		var a := PI / 2.0 * i / CAP
		rings.append([len / 2.0 + minf(p1[1], p1[2]) * 0.8 * sin(a), p1[1] * cos(a), p1[2] * cos(a)])
	const SEG := 24
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in rings.size():
		var r: Array = rings[ri]
		for k in SEG + 1:
			var ang := TAU * k / SEG
			st.set_uv(Vector2(float(k) / SEG, float(ri) / (rings.size() - 1)))
			st.add_vertex(Vector3(cos(ang) * r[1], r[0], sin(ang) * r[2]) * S)
	for ri in rings.size() - 1:
		for k in SEG:
			var v00 := ri * (SEG + 1) + k
			var v10 := v00 + SEG + 1
			st.add_index(v00)
			st.add_index(v01_of(v00))
			st.add_index(v10)
			st.add_index(v01_of(v00))
			st.add_index(v10 + 1)
			st.add_index(v10)
	st.generate_normals()
	_add(name, st.commit(), mat, shape)

static func v01_of(v: int) -> int:
	return v + 1

## Catmull-Rom between b and c
static func _cr(a: float, b: float, c: float, d: float, u: float) -> float:
	return 0.5 * (2.0 * b + (c - a) * u + (2.0 * a - 5.0 * b + 4.0 * c - d) * u * u + (3.0 * b - a - 3.0 * c + d) * u * u * u)

## A profile with its radii scaled (all of them, or only the width)
static func _scaled(prof: Array, k: float, width_only: bool = false) -> Array:
	var out := []
	for p in prof:
		out.append([p[0], p[1] if width_only else p[1] * k, p[2] * k])
	return out

## A profile grown outward by `by` pixels (a garment over the body)
static func _grown(prof: Array, by: float) -> Array:
	var out := []
	for p in prof:
		out.append([p[0], p[1] + by, p[2] + by])
	return out

func _sphere(name: String, r: float, mat: Material, shape: Vector3 = Vector3.ONE) -> void:
	var m := SphereMesh.new()
	m.radius = r * S
	m.height = r * 2.0 * S
	m.radial_segments = 28
	m.rings = 14
	_add(name, m, mat, shape)

## A cone or ring placed by _seg(): radius r_a at its first point, r_b at its second
## (a skirt is narrow at the hip, wide at the hem). _seg() gives its breadth.
func _cone(name: String, r_a: float, r_b: float, len: float, mat: Material) -> void:
	var m := CylinderMesh.new()
	m.top_radius = r_b * S        # +Y points from the first point to the second
	m.bottom_radius = r_a * S
	m.height = len * S
	m.radial_segments = 28
	m.rings = 1
	_add(name, m, mat)

func _light(name: String, color: Color, energy: float, range_m: float, parent: Node = null) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.set_meta("energy", energy)
	(parent if parent != null else self).add_child(l)
	_parts[name + "_light"] = l
	_lights.append(l)
	return l

# --- The weapon (built along +X from the grip, "+n" is down) -------------------

func _build_weapon() -> void:
	var c := cfg
	var steel := _mat(c.get("steel", Color("#a7adb8")), "metal")
	var hilt := _mat(c.get("hilt", Color("#4a3a2a")), "leather")
	var wood := _mat(c.get("wood", Color("#6b4a2e")), "wood")
	var gold := _mat(Color("#c9a659"), "metal")
	var kind: String = c.get("weapon", "")
	if kind == "" and c.has("cross"):
		kind = "relic"
	match kind:
		"sword", "greatsword":
			var big := kind == "greatsword"
			var blade := 44.0 if big else 34.0
			_rod(-4.5 - (2.5 if big else 0.0), 3.0, 1.4, hilt)
			_ball(Vector2(-5.5 - (2.5 if big else 0.0), 0), 2.0, gold)
			_block(Vector2(3.0, 0), Vector3(2.0, 12.0, 2.6), gold)
			_block(Vector2(4.0 + (blade - 4.0) / 2.0, 0), Vector3(blade - 4.0, 4.4 if big else 3.6, 1.0), steel)
			_block(Vector2(blade + 1.5, 0), Vector3(3.5, 1.8, 0.9), steel)
		"axe":
			_rod(-8.0, 30.0, 1.6, wood)
			_block(Vector2(25.0, -4.0), Vector3(7.0, 9.0, 1.6), steel)
			_block(Vector2(25.5, -8.5), Vector3(9.0, 2.5, 1.2), steel)
		"mace":
			_rod(-6.0, 24.0, 1.5, wood)
			_ball(Vector2(27.0, 0), 5.0, steel)
		"spade":
			_rod(-10.0, 30.0, 1.5, wood)
			_block(Vector2(34.5, 0), Vector3(9.0, 7.0, 1.2), steel)
		"bread":
			_ball(Vector2(0, 0), 4.5, _mat(Color("#c08a4a")))
		"spear":
			_rod(-24.0, 46.0, 1.5, wood)
			_tip(46.0, 57.0, 2.6, steel)
		"staff":
			_rod(-28.0, 34.0, 1.6, wood)
			var orb_c: Color = c.get("orb", Color("#ffd27a"))
			_ball(Vector2(37.0, 0), 3.6, _mat(orb_c, "glow"))
			var l := _light("orb", orb_c, 1.6, 3.2, _weapon)
			l.position = Vector3(37.0 * S, 0, 0)
		"crossbow":
			_rod(-8.0, 20.0, 2.0, wood)
			_arm_of(Vector2(17.0, -13.0), Vector2(18.5, 0), wood)
			_arm_of(Vector2(17.0, 13.0), Vector2(18.5, 0), wood)
			var bolt := _rod(10.0, 24.0, 0.8, wood)
			_parts["bolt"] = bolt
		"relic":
			var cm := _mat(c.get("cross", Color("#b8923e")), "metal")
			_rod(-3.0, 16.0, 1.3, cm)
			_block(Vector2(11.0, 0), Vector3(2.4, 9.0, 2.4), cm)
			var l := _light("relic", Color("#ff6a3a"), 1.2, 2.4, _weapon)
			l.position = Vector3(12.0 * S, 0, 0)

func _wpart(mesh: Mesh, mat: Material, at: Vector2, b: Basis = Basis.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = Vector3(at.x * S, -at.y * S, 0)
	mi.basis = b
	_weapon.add_child(mi)
	return mi

## A shaft along the weapon from x0 to x1
func _rod(x0: float, x1: float, r: float, mat: Material) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r * S
	m.bottom_radius = r * S
	m.height = (x1 - x0) * S
	m.radial_segments = 12
	m.rings = 1
	return _wpart(m, mat, Vector2((x0 + x1) / 2.0, 0), Basis(Vector3(0, 0, 1), -PI / 2.0))

func _tip(x0: float, x1: float, r: float, mat: Material) -> void:
	var m := CylinderMesh.new()
	m.top_radius = 0.0
	m.bottom_radius = r * S
	m.height = (x1 - x0) * S
	m.radial_segments = 6
	m.rings = 1
	_wpart(m, mat, Vector2((x0 + x1) / 2.0, 0), Basis(Vector3(0, 0, 1), -PI / 2.0))

func _block(at: Vector2, size: Vector3, mat: Material) -> void:
	var m := BoxMesh.new()
	m.size = size * S
	_wpart(m, mat, at)

func _ball(at: Vector2, r: float, mat: Material) -> void:
	var m := SphereMesh.new()
	m.radius = r * S
	m.height = r * 2.0 * S
	m.radial_segments = 20
	m.rings = 10
	_wpart(m, mat, at)

func _arm_of(a: Vector2, b: Vector2, mat: Material) -> void:
	var m := CylinderMesh.new()
	m.top_radius = 1.2 * S
	m.bottom_radius = 1.2 * S
	m.height = a.distance_to(b) * S
	m.radial_segments = 10
	var d := b - a
	_wpart(m, mat, (a + b) / 2.0, Basis(Vector3(0, 0, 1), atan2(-d.y, d.x) - PI / 2.0))

# --- Materials ----------------------------------------------------------------

## A softly lit material for one colour of one stuff (cloth, metal, skin, glow...),
## with a thin ink outline behind it and a faint rim of light round the edge.
## Shared within a figure, so a flash lights it all.
func _mat(color: Color, kind: String = "cloth", pattern: String = "", inked: bool = true) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s" % [color.to_html(), kind, pattern, inked]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	m.roughness = 0.85
	m.metallic_specular = 0.3
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.6
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	match kind:
		"metal":
			m.metallic = 0.55
			m.roughness = 0.35
			m.metallic_specular = 0.7
		"leather":
			m.roughness = 0.6
		"hair":
			m.roughness = 0.7
	if pattern != "":
		m.albedo_texture = _pattern(pattern)
		m.uv1_scale = Vector3(4, 4, 4)
	m.emission_enabled = true
	if kind == "glow":
		m.emission = color
		m.emission_energy_multiplier = 2.5
		_glow_mats.append(m)
	else:
		m.emission = Color.BLACK
		_mats.append(m)
	if inked:
		m.next_pass = _outline_mat()
	_mat_cache[key] = m
	return m

static func _outline_mat() -> ShaderMaterial:
	if _outline == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;
uniform vec4 ink : source_color = vec4(0.07, 0.05, 0.09, 1.0);
uniform float width = 0.0065;   // a fine line at full resolution, from the clash camera
void vertex() {
	VERTEX += NORMAL * width;
}
void fragment() {
	ALBEDO = ink.rgb;
}
"""
		_outline = ShaderMaterial.new()
		_outline.shader = sh
	return _outline

## Tiny tiling textures: mail rings and a cloth weave, light and dark around white
static func _pattern(kind: String) -> ImageTexture:
	if _patterns.has(kind):
		return _patterns[kind]
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for y in 8:
		for x in 8:
			var v := 1.0
			if kind == "mail":
				v = 1.12 if (x + (y / 2) % 2 * 2) % 4 < 2 else 0.78
				if y % 2 == 1:
					v *= 0.9
			else:
				v = 1.06 if (x + y) % 2 == 0 else 0.9
			img.set_pixel(x, y, Color(v, v, v) / 1.12)
	var tex := ImageTexture.create_from_image(img)
	_patterns[kind] = tex
	return tex
