class_name CharacterDesigns
extends RefCounted

## The shapes for every character, in each facing and pose.
## Humans share one body plan (`_human`), dressed by a config dictionary.
## Coordinates are pixels relative to the feet; y is negative upward.

const KINDS := ["knight", "cleric", "brigand", "brigand2", "risen", "priest",
	"woman", "gravedigger", "boy", "sick_man", "horse", "crow",
	"perrin", "deserter", "deserter_axe", "deserter_bow", "held", "tollkeeper",
	"baker", "physician", "agnes", "merchant", "sick_girl"]


static func frame_size(kind: String) -> Vector2i:
	match kind:
		"horse": return Vector2i(48, 40)
		"sick_man", "sick_girl": return Vector2i(40, 22)
		"crow": return Vector2i(16, 14)
	return Vector2i(32, 36)

static func build(kind: String, row: int, pose: Dictionary) -> Array:
	match kind:
		"horse": return _horse(row, pose)
		"crow": return _crow(pose)
		"sick_man": return _sick_man(pose)
		"sick_girl": return _sick_man(pose, _c("#ecd2b6"), _c("#c99a4e"), _c("#6f7f9c"))
	return _human(_config(kind), row, pose)

## A party member in particular gear: their usual design with each item's "look" laid over it
## (see data/items.json). Hex strings become colors; null removes that part.
static func build_dressed(kind: String, look: Dictionary, row: int, pose: Dictionary) -> Array:
	return _human(dressed_config(kind, look), row, pose)

static func dressed_config(kind: String, look: Dictionary) -> Dictionary:
	var cfg := _config(kind)
	for key in look:
		var v = look[key]
		if v == null:
			cfg.erase(key)
		elif v is String and v.begins_with("#"):
			cfg[key] = Color(v)
		elif v is float and key != "over_ragged":
			cfg[key] = v
		else:
			cfg[key] = int(v) if v is float else v
	# A hood or coif covers the hair; with neither, the hair the design started with comes back
	if not cfg.has("hair") and not ["hood", "coif", "wimple"].has(cfg.get("head", "")):
		var base := _config(kind)
		if base.has("hair"):
			cfg["hair"] = base.hair
	return cfg

# --- Palettes --------------------------------------------------------------

static func _c(hex: String) -> Color:
	return Color(hex)

static func _config(kind: String) -> Dictionary:
	match kind:
		"knight":
			# Aldric: a knight gone to seed. Mail coif, faded blue surcoat, drawn sword.
			return {
				"skin": _c("#d9a27e"), "eye": _c("#2a1d1a"), "brow": _c("#4a3226"),
				"head": "coif", "coif": _c("#8a8f9c"),
				"top": _c("#8a8f9c"), "top_kind": "metal", "top_pattern": "mail",
				"sleeve": _c("#8a8f9c"), "sleeve_kind": "metal", "sleeve_pattern": "mail",
				"over": _c("#3d5a8c"), "over_trim": _c("#c9a659"), "over_ragged": 3,
				"belt": _c("#5a3a22"), "buckle": _c("#e0c070"),
				"hose": _c("#4a3c33"), "boots": _c("#3a2518"), "hands": _c("#5a3a22"),
				"stubble": true, "scar": true,
				"weapon": "sword",
				# In 3D: a full plate harness (Stuffin3D, CC0), animated (see RiggedFigure3D)
				"rig": {"mesh": "res://assets/models/aldric/plate_mesh.res",
					"skin": "res://assets/models/aldric/plate_skin.res",
					"weapon": {"scene": "res://assets/models/aldric/longsword.glb",
						"size": 1.2, "length": 1.05, "grip": 1.0}},
			}
		"cleric":
			# Elara: a young woman. Long auburn hair going white in streaks, pale robe, a staff that glows.
			return {
				"build": "woman",
				"thin": true, "hair_streak": _c("#efe6d8"),
				"skin": _c("#f2c7a5"), "eye": _c("#3f74c9"), "brow": _c("#7a3a1e"),
				"hair": "long", "hair_c": _c("#a8461f"),
				"top": _c("#e8dcc0"), "sleeve": _c("#e8dcc0"),
				"skirt": _c("#e8dcc0"), "sash": _c("#4a6fae"),
				"hose": _c("#e8dcc0"), "boots": _c("#7a5a3c"), "hands": _c("#f2c7a5"),
				"weapon": "staff",
				# In 3D: built from the Quaternius kits, animated (see KitFigure3D)
				"rig": {"kit": "elara"},
			}
		"brigand":
			# The Hungry Brigand: hooded, bearded, a woodsman's axe.
			return {
				"skin": _c("#c48c6c"), "eye": _c("#1e1412"), "brow": _c("#3a2618"),
				"head": "hood", "hood": _c("#5c3a24"),
				"beard": _c("#3a2618"),
				"top": _c("#8c3f22"), "top_pattern": "weave", "sleeve": _c("#8c3f22"),
				"belt": _c("#3a2618"),
				"hose": _c("#4a3a2c"), "boots": _c("#2e2018"), "hands": _c("#c48c6c"),
				"thin": true, "weapon": "axe",
				"rig": {"kit": "brigand"},
			}
		"brigand2":
			# The Thin Brigand: bareheaded, cropped hair, a boar spear.
			return {
				"skin": _c("#d4a080"), "eye": _c("#1e1412"), "brow": _c("#2e2418"),
				"hair": "short", "hair_c": _c("#3b3226"),
				"top": _c("#6b6a3a"), "top_pattern": "weave", "sleeve": _c("#6b6a3a"),
				"belt": _c("#3a2618"),
				"hose": _c("#3c3a30"), "boots": _c("#2e2018"), "hands": _c("#d4a080"),
				"thin": true, "tall": true, "weapon": "spear",
				"rig": {"kit": "brigand2"},
			}
		"risen":
			# The dead, walking: grave-pale skin, a torn shroud, arms reaching.
			return {
				"skin": _c("#8f9e86"), "eye": _c("#120c10"), "sockets": true,
				"hair": "short", "hair_c": _c("#4a4838"),
				"top": _c("#b5ae98"), "sleeve": _c("#8f9e86"), "sleeve_kind": "skin",
				"skirt": _c("#b5ae98"), "skirt_ragged": 7,
				"hose": _c("#8f9e86"), "boots": _c("#6f7c68"), "hands": _c("#8f9e86"),
				"hunch": true, "reach": true, "thin": true,
				"rig": {"kit": "risen"},       # or "risen_f": see BattleFigure.config_for
			}
		"priest":
			# Father Osric: black cassock, white collar, tonsure, eyes like coals.
			return {
				"skin": _c("#e0d2c4"), "eye": _c("#ff3a24"), "glow_eyes": true, "brow": _c("#6a6460"),
				"hair": "tonsure", "hair_c": _c("#8a847c"),
				"top": _c("#24202a"), "sleeve": _c("#24202a"),
				"skirt": _c("#24202a"), "collar": _c("#eeeae0"),
				"cross": _c("#b8923e"),
				"hose": _c("#24202a"), "boots": _c("#1a1418"), "hands": _c("#e0d2c4"),
				"tall": true,
				"rig": {"kit": "osric"},
			}
		"woman":
			# Maud: an older village woman in a wimple, apron over a russet wool dress.
			return {
				"build": "woman",
				"skin": _c("#e0ae8e"), "eye": _c("#2a1d1a"), "brow": _c("#6a5a50"),
				"head": "wimple", "wimple": _c("#ebe4d2"),
				"top": _c("#6e5040"), "sleeve": _c("#6e5040"),
				"skirt": _c("#5e4436"), "apron": _c("#cfc4a6"),
				"hose": _c("#5e4436"), "boots": _c("#3a2a22"), "hands": _c("#e0ae8e"),
				"rig": {"kit": "woman"},
			}
		"gravedigger":
			# The gravedigger: felt cap, grey stubble, earth-stained clothes, a spade.
			return {
				"skin": _c("#c99878"), "eye": _c("#1e1412"), "brow": _c("#8a8478"),
				"head": "cap", "cap": _c("#5a4a36"), "hair": "short", "hair_c": _c("#8a8478"),
				"stubble": true,
				"top": _c("#5e5a48"), "top_pattern": "weave", "sleeve": _c("#5e5a48"),
				"apron": _c("#6e4c30"), "apron_kind": "leather",
				"belt": _c("#3a2618"),
				"hose": _c("#4a4236"), "boots": _c("#3a2a1c"), "hands": _c("#c99878"),
				"weapon": "spade",
				"rig": {"kit": "gravedigger"},
			}
		"perrin":
			# Perrin: a bridge guard in a quilted coat too big for her, cropped dark hair, a spear.
			return {
				"build": "woman",
				"skin": _c("#c98f68"), "eye": _c("#2a1d1a"), "brow": _c("#2c1f1a"),
				"hair": "messy", "hair_c": _c("#33241f"),
				"top": _c("#b98a36"), "top_pattern": "weave", "sleeve": _c("#b98a36"),
				"over": _c("#3d5f8e"), "belt": _c("#3a2618"), "buckle": _c("#c8ccd4"),
				"hose": _c("#4b4a52"), "boots": _c("#3a2a1c"), "hands": _c("#c98f68"),
				"thin": true, "weapon": "spear",
				"rig": {"kit": "perrin"},
			}
		"deserter":
			# A soldier who walked away from the war: mail hood, stained red coat, a sword.
			return {
				"skin": _c("#cf9a78"), "eye": _c("#1e1412"), "brow": _c("#3a2a20"),
				"head": "coif", "coif": _c("#4a4850"), "stubble": true,
				"top": _c("#6e2c24"), "top_pattern": "weave", "sleeve": _c("#4a4850"), "sleeve_kind": "metal", "sleeve_pattern": "mail",
				"over": _c("#6e2c24"), "over_ragged": 5, "belt": _c("#3a2618"),
				"hose": _c("#3c3a36"), "boots": _c("#2e2018"), "hands": _c("#3a2618"),
				"weapon": "sword",
				"rig": {"kit": "deserter"},
			}
		"deserter_axe":
			return {
				"skin": _c("#b98260"), "eye": _c("#1e1412"), "brow": _c("#7a4020"),
				"head": "hood", "hood": _c("#3a2a28"), "beard": _c("#8a4a24"),
				"top": _c("#6e2c24"), "top_pattern": "weave", "sleeve": _c("#6e2c24"),
				"belt": _c("#3a2618"),
				"hose": _c("#3c3a36"), "boots": _c("#2e2018"), "hands": _c("#b98260"),
				"weapon": "axe",
				"rig": {"kit": "deserter_axe"},
			}
		"deserter_bow":
			return {
				"skin": _c("#d8a684"), "eye": _c("#1e1412"), "brow": _c("#5a4630"),
				"head": "cap", "cap": _c("#3a2a28"), "hair": "short", "hair_c": _c("#5a4630"),
				"top": _c("#7c3a2c"), "top_pattern": "weave", "sleeve": _c("#7c3a2c"),
				"belt": _c("#3a2618"),
				"hose": _c("#3c3a36"), "boots": _c("#2e2018"), "hands": _c("#d8a684"),
				"thin": true, "weapon": "crossbow",
				"rig": {"kit": "deserter_bow"},
			}
		"held":
			# The people of Staithe who should have died: everyday clothes, waxen skin, lantern light in the eyes.
			return {
				"skin": _c("#b9b79a"), "eye": _c("#ffcf6a"), "brow": _c("#6a6450"), "candle_eyes": true,
				"hair": "short", "hair_c": _c("#5c5646"),
				"top": _c("#8a7f68"), "sleeve": _c("#8a7f68"),
				"skirt": _c("#746a56"), "skirt_ragged": 3,
				"hose": _c("#4a4a4a"), "boots": _c("#38302a"), "hands": _c("#b9b79a"),
				"hunch": true, "thin": true,
				"rig": {"kit": "held"},       # or "held_f": see BattleFigure.config_for
			}
		"tollkeeper":
			# Corwin: grey-bearded, a long river-green coat, a boathook.
			return {
				"skin": _c("#c9a080"), "eye": _c("#2a1d1a"), "brow": _c("#8c867a"),
				"hair": "short", "hair_c": _c("#8c867a"), "beard": _c("#9a9488"),
				"top": _c("#2f5a52"), "sleeve": _c("#2f5a52"), "skirt": _c("#2f5a52"),
				"belt": _c("#5a3a22"), "buckle": _c("#e0c070"),
				"hose": _c("#3c3a36"), "boots": _c("#2e2018"), "hands": _c("#c9a080"),
				"weapon": "spear",
				"rig": {"kit": "tollkeeper"},
			}
		"baker":
			return {
				"skin": _c("#e0a884"), "eye": _c("#2a1d1a"), "brow": _c("#7a5030"),
				"head": "cap", "cap": _c("#efe8d8"), "hair": "short", "hair_c": _c("#7a5030"),
				"top": _c("#b5653c"), "sleeve": _c("#e8dcc0"),
				"apron": _c("#f0e8d6"),
				"hose": _c("#5a4a3a"), "boots": _c("#3a2a1c"), "hands": _c("#e0a884"),
				"weapon": "bread",
				"rig": {"kit": "baker"},
			}
		"physician":
			# Master Aylward: a long oxblood gown, a black hood, the look of a man with nothing to do.
			return {
				"skin": _c("#e2bd9e"), "eye": _c("#2a1d1a"), "brow": _c("#b0aaa0"),
				"head": "hood", "hood": _c("#26222a"),
				"top": _c("#7a2430"), "sleeve": _c("#7a2430"), "skirt": _c("#7a2430"),
				"belt": _c("#2a1c18"), "buckle": _c("#e0c070"), "collar": _c("#eeeae0"),
				"hose": _c("#26222a"), "boots": _c("#1a1418"), "hands": _c("#e2bd9e"),
				"thin": true, "tall": true,
				"rig": {"kit": "physician"},
			}
		"agnes":
			# Agnes: brown hair down, a moss-green dress, sleeves rolled.
			return {
				"build": "woman",
				"skin": _c("#e4b592"), "eye": _c("#3a4a2a"), "brow": _c("#4e3422"),
				"hair": "long", "hair_c": _c("#5e3e28"),
				"top": _c("#5f7248"), "sleeve": _c("#e2d6bc"), "skirt": _c("#5f7248"),
				"sash": _c("#c9b070"), "apron": _c("#d8ccb0"),
				"hose": _c("#5f7248"), "boots": _c("#3a2a22"), "hands": _c("#e4b592"),
				"thin": true,
				"rig": {"kit": "agnes"},
			}
		"merchant":
			return {
				"skin": _c("#b07a54"), "eye": _c("#1e1412"), "brow": _c("#241a18"),
				"head": "hood", "hood": _c("#a3342c"), "beard": _c("#241a18"),
				"top": _c("#2f4a7a"), "sleeve": _c("#2f4a7a"), "skirt": _c("#2f4a7a"),
				"belt": _c("#c9a659"), "buckle": _c("#fff0b0"),
				"hose": _c("#26222a"), "boots": _c("#3a2518"), "hands": _c("#b07a54"),
				"rig": {"kit": "merchant"},
			}
		"boy":
			# Wat: a small boy with straw hair, carrying the bread.
			return {
				"child": true, "small": true,
				"skin": _c("#f0c09c"), "eye": _c("#2a1d1a"), "brow": _c("#a07a3a"),
				"hair": "messy", "hair_c": _c("#d6a84a"),
				"top": _c("#5e7a44"), "sleeve": _c("#5e7a44"),
				"belt": _c("#6a4a2a"),
				"hose": _c("#f0c09c"), "hose_kind": "skin", "boots": _c("#6a4a2a"), "hands": _c("#f0c09c"),
				"weapon": "bread",
				"rig": {"kit": "boy"},
			}
		"sick_man":
			# Drawn by _sick_man in 2D; in 3D, lying on a pallet under a blanket
			return {
				"skin": _c("#cdb092"), "eye": _c("#2a1d1a"), "brow": _c("#4a3a2c"),
				"hair": "short", "hair_c": _c("#4a3a2c"),
				"top": _c("#a8a090"), "sleeve": _c("#a8a090"),
				"hose": _c("#8e8676"), "boots": _c("#8e8676"), "hands": _c("#cdb092"),
				"rig": {"kit": "sick_man"},
			}
		"sick_girl":
			# Linnet: a girl with the sickness, lying on a pallet under a blanket.
			return {
				"build": "woman", "child": true, "small": true,
				"skin": _c("#d8c0a4"), "eye": _c("#2a1d1a"), "brow": _c("#5a4228"),
				"hair": "long", "hair_c": _c("#7a5a38"),
				"top": _c("#c8c0ae"), "sleeve": _c("#c8c0ae"),
				"hose": _c("#c8c0ae"), "boots": _c("#c8c0ae"), "hands": _c("#d8c0a4"),
				"rig": {"kit": "sick_girl"},
			}
	return {
		"skin": _c("#d9a27e"), "eye": _c("#2a1d1a"), "brow": _c("#4a3226"),
		"hair": "short", "hair_c": _c("#4a3226"),
		"top": _c("#6a6a6a"), "sleeve": _c("#6a6a6a"),
		"hose": _c("#4a4236"), "boots": _c("#3a2a1c"), "hands": _c("#d9a27e"),
	}

# --- People ----------------------------------------------------------------

static func _human(cfg: Dictionary, row: int, pose: Dictionary) -> Array:
	var out: Array = []
	var side := row == CharacterArt.ROW_SIDE
	var back := row == CharacterArt.ROW_UP
	var child: bool = cfg.get("child", false)
	var small: bool = cfg.get("small", false)

	# Proportions
	var leg := 9.0 if not child else 7.0
	var torso := 8.0 if not child else 6.5
	var head_r := 4.6 if not child else 4.4
	var sw := 4.6 if not child else 3.7          # shoulder half-width (front)
	var hw := 3.6 if not child else 3.0          # hip half-width
	if small:
		leg -= 1.0
		torso -= 0.5
		head_r -= 0.2
	if cfg.get("tall", false):
		leg += 1.0
	if cfg.get("thin", false):
		sw -= 0.4
		hw -= 0.3
	if side:
		sw = sw * 0.68
		hw = hw * 0.8

	var bob: float = pose.bob
	var br: float = pose.breathe
	var stride: float = pose.stride
	var hip := -leg + bob
	var shoulder := hip - torso + br
	var head_y := shoulder - head_r + 0.8
	var hunch: bool = cfg.get("hunch", false)
	var head_x := 0.0
	if side:
		head_x = 0.6
	if hunch:
		head_y += 2.0
		if side:
			head_x += 2.4

	var skin := CharacterArt.mat(cfg.skin, "skin")
	var hose := CharacterArt.mat(cfg.hose, cfg.get("hose_kind", "cloth"))
	var boots := CharacterArt.mat(cfg.boots, "leather")
	var top := CharacterArt.mat(cfg.top, cfg.get("top_kind", "cloth"))
	var sleeve := CharacterArt.mat(cfg.sleeve, cfg.get("sleeve_kind", "cloth"))
	var hands := CharacterArt.mat(cfg.hands, "leather" if cfg.hands != cfg.skin else "skin")
	var top_o := {"pattern": cfg.get("top_pattern", "")}
	var sleeve_o := {"pattern": cfg.get("sleeve_pattern", "")}

	# Legs and boots
	if side:
		for s in [-1, 1]:
			var x: float = stride * 0.55 * s
			var z := 1.2 if s > 0 else 0.4
			var t := 0 if s > 0 else -1
			out.append(CharacterArt.box(x - 1.5, hip, x + 1.5, -2.5, hose, z, {"tone": t}))
			out.append(CharacterArt.box(x - 1.5, -3.0, x + 2.5, 0.0, boots, z + 0.05, {"tone": t}))
	else:
		for s in [-1, 1]:
			var lifted: bool = pose.lift == s
			var foot := -1.0 if lifted else 0.0
			var x0 := -3.0 if s < 0 else 0.0
			# The right leg sits a hair in front, so a thin shadow separates the two
			var lz := 1.0 if s < 0 else 1.6
			out.append(CharacterArt.box(x0, hip, x0 + 3.0, foot - 2.5, hose, lz))
			out.append(CharacterArt.box(x0, foot - 3.0, x0 + 3.0, foot, boots, lz + 0.1))

	# Long skirts and robes reach to the ankles
	if cfg.has("skirt"):
		var sk := CharacterArt.mat(cfg.skirt)
		var hem := -1.5
		var opts := {}
		if cfg.has("skirt_ragged"):
			opts["ragged"] = cfg.skirt_ragged
		var sx := 0.3 if side else 0.0
		out.append(CharacterArt.taper(sx, hip - 2.0, hw + 0.4, hem, hw + (1.6 if side else 2.4), sk, 2.0, opts))

	# Torso
	var tx := 0.4 if side else 0.0
	out.append(CharacterArt.taper(tx, shoulder, sw, hip + 1.0, hw, top, 3.0, top_o))

	# Surcoat or tabard: a panel over the torso, down past the hips
	if cfg.has("over"):
		var ov := CharacterArt.mat(cfg.over)
		var o := {"ragged": cfg.get("over_ragged", 0)} if cfg.has("over_ragged") else {}
		out.append(CharacterArt.taper(tx, shoulder + 1.5, sw - 0.8, hip + 4.5, hw + 0.6, ov, 3.4, o))
		if cfg.has("over_trim") and not back:
			var trim := CharacterArt.mat(cfg.over_trim, "metal")
			if side:
				out.append(CharacterArt.box(tx + sw - 1.6, shoulder + 2.0, tx + sw - 0.6, hip + 3.5, trim, 3.45, {"flat": true}))
			else:
				out.append(CharacterArt.box(-0.5, shoulder + 2.0, 0.5, hip + 4.0, trim, 3.45, {"flat": true}))

	# Apron (front only)
	if cfg.has("apron") and not back:
		var ap := CharacterArt.mat(cfg.apron, cfg.get("apron_kind", "cloth"))
		if side:
			out.append(CharacterArt.taper(tx + 1.6, hip - 2.5, 1.4, -2.5, 2.0, ap, 3.6))
		else:
			out.append(CharacterArt.taper(0, hip - 2.5, hw - 0.6, -2.5, hw + 0.4, ap, 3.6))

	# Belt or sash
	if cfg.has("belt") or cfg.has("sash"):
		var bm := CharacterArt.mat(cfg.get("belt", cfg.get("sash", Color.BROWN)), "leather" if cfg.has("belt") else "cloth")
		out.append(CharacterArt.box(tx - hw - 0.2, hip - 1.0, tx + hw + 0.2, hip + 0.2, bm, 3.8))
		if cfg.has("buckle") and not back:
			out.append(CharacterArt.px(int(floor(tx + (1.0 if side else 0.0))) - (0 if side else 1), int(floor(hip - 1.0)), cfg.buckle))

	# Collar
	if cfg.has("collar"):
		var col := CharacterArt.mat(cfg.collar)
		out.append(CharacterArt.box(tx - 1.6, shoulder - 0.4, tx + 1.6, shoulder + 1.0, col, 5.2, {"flat": true}))

	# Cross on the chest
	if cfg.has("cross") and not back:
		var cc: Color = cfg.cross
		var cx := int(floor(tx + (1.0 if side else 0.0)))
		var cy := int(floor(shoulder + 2.0))
		if side:
			out.append(CharacterArt.px(cx + 1, cy, cc))
			out.append(CharacterArt.px(cx + 1, cy + 1, cc))
		else:
			for d in [Vector2i(-1, 1), Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3), Vector2i(1, 1)]:
				out.append(CharacterArt.px(cx + d.x - 1 + 1, cy + d.y, cc.darkened(0.15) if d.y == 3 else cc))

	# Arms and hands
	var hand_y := hip + 0.5
	var reach: bool = cfg.get("reach", false)
	var front_hand := Vector2.ZERO
	if side:
		var swing := -stride * 0.7
		var sh_pt := Vector2(tx, shoulder + 1.2)
		var far_hand := sh_pt + Vector2(-swing, hand_y - sh_pt.y)
		var near_hand := sh_pt + Vector2(swing, hand_y - sh_pt.y)
		if reach:
			far_hand = sh_pt + Vector2(5.5, 1.0)
			near_hand = sh_pt + Vector2(6.5, 2.5)
		out.append(CharacterArt.line(sh_pt, far_hand, 2.4, sleeve, 0.8, {"tone": -1, "pattern": sleeve_o.pattern}))
		out.append(CharacterArt.ellipse(far_hand.x, far_hand.y, 1.2, 1.2, hands, 0.85, {"tone": -1}))
		out.append(CharacterArt.line(sh_pt, near_hand, 2.4, sleeve, 4.2, sleeve_o))
		out.append(CharacterArt.ellipse(near_hand.x, near_hand.y, 1.25, 1.25, hands, 4.3))
		front_hand = near_hand
	else:
		for s in [-1, 1]:
			var ax: float = s * (sw + 0.6)
			var lift_hand := 0.0
			if pose.lift == -s:
				lift_hand = -0.8
			var top_pt := Vector2(ax - s * 0.3, shoulder + 1.0)
			var hand := Vector2(ax + s * 0.3, hand_y + lift_hand)
			var arm_z := 4.0
			if reach and not back:
				hand = Vector2(s * 2.2, shoulder + 3.5)
				arm_z = 4.6
			out.append(CharacterArt.line(top_pt, hand, 2.4, sleeve, arm_z, sleeve_o))
			out.append(CharacterArt.ellipse(hand.x, hand.y, 1.25, 1.25, hands, arm_z + 0.1 if not reach else 6.5))
			if s > 0:
				front_hand = hand

	# Neck
	out.append(CharacterArt.box(head_x - 1.3, shoulder - 1.6, head_x + 1.3, shoulder + 0.6, skin, 2.6))

	# Head
	out.append(CharacterArt.ellipse(head_x, head_y, head_r, head_r, skin, 6.0))

	_head_wear(out, cfg, row, head_x, head_y, head_r, shoulder, sw)
	if not back:
		_face(out, cfg, side, head_x, head_y, head_r)

	_weapon(out, cfg, row, front_hand, sw, pose)
	return out

static func _head_wear(out: Array, cfg: Dictionary, row: int, hx: float, hy: float, r: float, shoulder: float, sw: float) -> void:
	var side := row == CharacterArt.ROW_SIDE
	var back := row == CharacterArt.ROW_UP
	var skin := CharacterArt.mat(cfg.skin, "skin")
	var hood: String = cfg.get("head", "")

	if hood == "coif" or hood == "hood" or hood == "wimple":
		var key: String = {"coif": "coif", "hood": "hood", "wimple": "wimple"}[hood]
		var kind := "metal" if hood == "coif" else "cloth"
		var m := CharacterArt.mat(cfg[key], kind)
		var o := {"pattern": "mail"} if hood == "coif" else {}
		var drape := 2.5 if hood == "wimple" else 1.8
		# The cloth or mail around the head, and the mantle over the shoulders
		var peak := 1.4 if hood == "hood" else 0.6
		out.append(CharacterArt.ellipse(hx - (0.4 if side else 0.0), hy - 0.3 - peak * 0.4, r + 0.9, r + 0.9 + peak * 0.4, m, 6.5, o))
		out.append(CharacterArt.taper(hx * 0.5, shoulder - 2.0, r - 0.6, shoulder + drape, sw + (0.4 if not side else 0.9), m, 4.7, o))
		if not back:
			# Face opening
			if side:
				out.append(CharacterArt.ellipse(hx + 1.9, hy + 0.7, 2.7, r - 1.0, skin, 6.6, {"clip": [hx - 0.2, -99, 99, 99]}))
			else:
				out.append(CharacterArt.ellipse(hx, hy + 0.8, r - 1.4, r - 1.1, skin, 6.6))
		return

	var hair_style: String = cfg.get("hair", "")
	if hair_style != "":
		var hm := CharacterArt.mat(cfg.hair_c, "hair")
		match hair_style:
			"short", "messy":
				if back:
					out.append(CharacterArt.ellipse(hx, hy - 0.2, r + 0.5, r + 0.4, hm, 7.0))
				elif side:
					out.append(CharacterArt.ellipse(hx - 0.5, hy - 0.5, r + 0.5, r + 0.3, hm, 7.0, {"clip": [-99, -99, hx + 0.2, 99]}))
					out.append(CharacterArt.ellipse(hx - 0.2, hy - 0.6, r + 0.5, r + 0.2, hm, 7.0, {"clip": [-99, -99, 99, hy - 1.6]}))
				else:
					out.append(CharacterArt.ellipse(hx, hy - 0.6, r + 0.5, r + 0.2, hm, 7.0, {"clip": [-99, -99, 99, hy - 1.2]}))
					out.append(CharacterArt.box(hx - r - 0.4, hy - 1.6, hx - r + 1.0, hy + 1.0, hm, 7.0))
					out.append(CharacterArt.box(hx + r - 1.0, hy - 1.6, hx + r + 0.4, hy + 1.0, hm, 7.0))
				if hair_style == "messy":
					var top := int(floor(hy - r - 1.0))
					var hcol: Color = hm.ramp[3]
					for dx in [-3, -1, 1, 2]:
						out.append(CharacterArt.px(int(floor(hx)) + dx, top + (1 if dx % 2 == 0 else 0), hcol, 7.5))
			"long":
				if back:
					out.append(CharacterArt.taper(hx, hy - 1.0, r + 0.3, shoulder + 3.5, r - 0.2, hm, 7.0))
					out.append(CharacterArt.ellipse(hx, hy - 0.4, r + 0.4, r + 0.3, hm, 7.1))
				elif side:
					out.append(CharacterArt.taper(hx - 1.6, hy, r - 1.2, shoulder + 3.0, r - 1.8, hm, 5.5))
					out.append(CharacterArt.ellipse(hx - 0.5, hy - 0.5, r + 0.4, r + 0.3, hm, 7.0, {"clip": [-99, -99, hx - 0.4, 99]}))
					out.append(CharacterArt.ellipse(hx - 0.2, hy - 0.6, r + 0.4, r + 0.2, hm, 7.0, {"clip": [-99, -99, 99, hy - 1.8]}))
				else:
					out.append(CharacterArt.taper(hx, hy - 1.0, r + 0.4, shoulder + 2.5, r + 0.2, hm, 2.7))
					out.append(CharacterArt.ellipse(hx, hy - 0.6, r + 0.4, r + 0.2, hm, 7.0, {"clip": [-99, -99, 99, hy - 1.6]}))
					out.append(CharacterArt.box(hx - r - 0.4, hy - 1.6, hx - r + 0.9, hy + 3.2, hm, 7.0))
					out.append(CharacterArt.box(hx + r - 0.9, hy - 1.6, hx + r + 0.4, hy + 3.2, hm, 7.0))
		if hair_style == "long" and cfg.has("hair_streak"):
			# A lock gone white, on the side away from her staff
			var streak := CharacterArt.mat(cfg.hair_streak, "hair")
			var lx := hx - 0.6 if side else (hx + r - 0.8 if back else hx - r + 0.4)
			out.append(CharacterArt.line(Vector2(lx, hy - 2.6), Vector2(lx - (1.0 if side else 0.0), hy + (3.4 if not back else 5.0)), 1.3, streak, 7.2))
		match hair_style:
			"tonsure":
				# A ring of hair around a shaved crown
				var band := [-99, hy - 2.2, 99, hy + 0.2]
				if back:
					band = [-99, hy - 3.0, 99, hy + 2.5]
				var clip_x := 99.0 if not side else hx + 0.6
				out.append(CharacterArt.ellipse(hx - (0.4 if side else 0.0), hy - 0.2, r + 0.5, r + 0.4, hm, 7.0,
					{"clip": [-99, band[1], clip_x, band[3]]}))

	if hood == "cap":
		var cm := CharacterArt.mat(cfg.cap)
		out.append(CharacterArt.ellipse(hx - (0.3 if side else 0.0), hy - 1.8, r + 0.6, r - 0.8, cm, 7.6, {"clip": [-99, -99, 99, hy - 1.4]}))
		out.append(CharacterArt.box(hx - r - 0.6, hy - 2.2, hx + r + (1.4 if side else 0.6), hy - 1.2, cm, 7.7, {"tone": -1}))

static func _face(out: Array, cfg: Dictionary, side: bool, hx: float, hy: float, r: float) -> void:
	var child: bool = cfg.get("child", false)
	var eye: Color = cfg.eye
	var brow: Color = cfg.get("brow", eye)
	var ey := int(floor(hy + 0.6))
	var xs: Array = [int(floor(hx + 2.0))] if side else [int(floor(hx)) - 2, int(floor(hx)) + 1]
	for x in xs:
		if cfg.get("sockets", false):
			out.append(CharacterArt.px(x, ey, eye, 9))
			out.append(CharacterArt.px(x, ey + 1, eye.lightened(0.15), 9))
			continue
		out.append(CharacterArt.px(x, ey, eye, 9))
		if child:
			out.append(CharacterArt.px(x, ey + 1, eye.darkened(0.35), 9))
		if not child:
			out.append(CharacterArt.px(x, ey - 1, brow, 9))
		if cfg.get("candle_eyes", false):
			out.append(CharacterArt.halo(x + 0.5, ey + 0.5, 2.0, Color(1.0, 0.8, 0.4), 0.5))
		if cfg.get("glow_eyes", false):
			out.append(CharacterArt.halo(x + 0.5, ey + 0.5, 2.2, Color(1.0, 0.25, 0.12), 0.55))

	var skin := CharacterArt.mat(cfg.skin, "skin")
	if cfg.has("beard"):
		var bm := CharacterArt.mat(cfg.beard, "hair")
		if side:
			out.append(CharacterArt.ellipse(hx + 1.6, hy + 2.6, 2.6, 2.3, bm, 8.0, {"clip": [hx - 0.5, hy + 1.6, 99, 99]}))
		else:
			out.append(CharacterArt.ellipse(hx, hy + 2.6, r - 1.0, 2.6, bm, 8.0, {"clip": [-99, hy + 1.6, 99, 99]}))
	elif cfg.get("stubble", false):
		var stub := CharacterArt.mat(Color(cfg.skin).darkened(0.22), "skin")
		if side:
			out.append(CharacterArt.ellipse(hx + 1.4, hy + 2.4, 2.6, 2.0, stub, 8.0, {"clip": [hx + 0.2, hy + 2.0, 99, 99], "flat": true}))
		else:
			out.append(CharacterArt.ellipse(hx, hy + 2.2, r - 1.6, 2.0, stub, 8.0, {"clip": [-99, hy + 2.0, 99, 99], "flat": true}))
	if cfg.get("scar", false) and not side:
		out.append(CharacterArt.px(int(floor(hx)) + 2, ey + 1, skin.ramp[4].lerp(Color(0.85, 0.55, 0.5), 0.5), 9))

	# A hint of a mouth for adults, set in shadow
	if not child and not cfg.has("beard"):
		var mx := int(floor(hx + 2.5)) if side else int(floor(hx)) - 1
		var my := ey + 3
		out.append(CharacterArt.px(mx, my, skin.ramp[0], 8.5))
		if not side:
			out.append(CharacterArt.px(mx + 1, my, skin.ramp[0], 8.5))

static func _weapon(out: Array, cfg: Dictionary, row: int, hand: Vector2, sw: float, pose: Dictionary) -> void:
	var w: String = cfg.get("weapon", "")
	if w == "":
		return
	var side := row == CharacterArt.ROW_SIDE
	var back := row == CharacterArt.ROW_UP
	# Seen from behind, the held item is on the other side and behind the body
	var h := hand
	var z := 4.4
	if back:
		h.x = -hand.x
		z = 0.3
	var steel := CharacterArt.mat(cfg.get("steel", _c("#c3c9d6")), "metal")
	var wood := CharacterArt.mat(cfg.get("wood", _c("#7a5434")), "wood")
	var dark_wood := CharacterArt.mat(cfg.get("wood", _c("#4f3622")), "wood")
	var guard := CharacterArt.mat(_c("#c9a659"), "metal")
	var grip := CharacterArt.mat(cfg.get("hilt", _c("#5a3a22")), "leather")
	match w:
		"sword":
			var tip := Vector2(h.x + (2.5 if side else 0.6), -1.0)
			out.append(CharacterArt.line(Vector2(h.x, h.y + 1.2), tip, 1.6, steel, z - 0.05))
			out.append(CharacterArt.line(Vector2(h.x - 1.8, h.y + 0.9), Vector2(h.x + 1.8, h.y + 0.9), 1.0, guard, z + 0.1))
			out.append(CharacterArt.line(Vector2(h.x, h.y - 2.0), Vector2(h.x, h.y - 0.5), 1.2, grip, z - 0.1))
			out.append(CharacterArt.px(int(floor(h.x)), int(floor(h.y - 2.6)), _c("#e0c070"), z + 0.2))
		"greatsword":
			# Held point-down and leaned on: a broad blade to the ground, a long grip above the hand
			var foot := Vector2(h.x + (1.5 if side else 0.4), -0.5)
			out.append(CharacterArt.line(Vector2(h.x, h.y + 1.5), foot, 2.4, steel, z - 0.05))
			out.append(CharacterArt.line(Vector2(h.x - 2.6, h.y + 1.0), Vector2(h.x + 2.6, h.y + 1.0), 1.1, CharacterArt.mat(_c("#5a5650"), "metal"), z + 0.1))
			out.append(CharacterArt.line(Vector2(h.x, h.y - 4.0), Vector2(h.x, h.y + 0.4), 1.2, grip, z - 0.1))
			out.append(CharacterArt.ellipse(h.x, h.y - 4.6, 1.0, 1.0, CharacterArt.mat(_c("#5a5650"), "metal"), z + 0.15))
		"mace":
			var top := Vector2(h.x + (1.4 if side else 0.3), h.y - 8.0)
			var foot := Vector2(h.x, h.y + 2.5)
			out.append(CharacterArt.line(top, foot, 1.3, CharacterArt.mat(_c("#4a4a50"), "metal"), z - 0.1))
			out.append(CharacterArt.ellipse(top.x, top.y - 0.5, 2.0, 2.6, steel, z + 0.05))
			for fy in [-2.0, 0.0, 2.0]:
				out.append(CharacterArt.px(int(floor(top.x)) - 2, int(floor(top.y + fy - 0.5)), cfg.get("steel", _c("#c3c9d6")).darkened(0.45), z + 0.2))
		"staff":
			var top := Vector2(h.x + (0.8 if side else 0.3), h.y - 17.0)
			var foot := Vector2(h.x + (0.2 if side else 0.3), -0.5)
			out.append(CharacterArt.line(top, foot, 1.6, wood, z - 0.1))
			var glow: Color = cfg.get("orb", _c("#ffe9a0"))
			var orb := CharacterArt.mat(glow, "glow")
			out.append(CharacterArt.ellipse(top.x, top.y - 1.0, 1.6, 1.6, orb, z + 0.2))
			out.append(CharacterArt.halo(top.x, top.y - 1.0, 5.5, glow.lerp(Color(1.0, 0.85, 0.45), 0.35), 0.5))
		"spear":
			var top := Vector2(h.x + (1.2 if side else 0.2), h.y - 19.0)
			var foot := Vector2(h.x + (0.1 if side else 0.2), -0.5)
			out.append(CharacterArt.line(top, foot, 1.5, dark_wood, z - 0.1))
			out.append(CharacterArt.taper(top.x, top.y - 4.0, 0.2, top.y + 0.5, 1.4, steel, z))
		"axe":
			var top := Vector2(h.x + (1.0 if side else 0.2), h.y - 9.0)
			var foot := Vector2(h.x, h.y + 3.5)
			out.append(CharacterArt.line(top, foot, 1.5, wood, z - 0.1))
			var dir := 1.0 if (side or not back) else -1.0
			out.append(CharacterArt.taper(top.x + dir * 1.8, top.y - 1.5, 1.2, top.y + 3.0, 2.2, steel, z + 0.05))
		"crossbow":
			var y := h.y - 1.0
			out.append(CharacterArt.line(Vector2(h.x - 1.0, y + 3.0), Vector2(h.x + (3.0 if side else 0.5), y - 4.5), 1.6, wood, z))
			out.append(CharacterArt.line(Vector2(h.x - 4.0, y - 2.0), Vector2(h.x + 4.5, y - 3.5), 1.3, steel, z + 0.1))
		"spade":
			var top := Vector2(h.x + 0.3, h.y - 8.0)
			var foot := Vector2(h.x + (1.5 if side else 0.3), -3.5)
			out.append(CharacterArt.line(top, foot, 1.4, wood, z - 0.1))
			out.append(CharacterArt.line(Vector2(top.x - 1.4, top.y), Vector2(top.x + 1.4, top.y), 1.2, wood, z - 0.1))
			out.append(CharacterArt.taper(foot.x, foot.y - 1.0, 1.4, foot.y + 3.2, 1.9, CharacterArt.mat(_c("#8f8a80"), "metal"), z))
		"bread":
			if back:
				return
			var bread := CharacterArt.mat(_c("#c98a44"), "wood")
			var bx := h.x - (1.0 if not side else -1.0)
			out.append(CharacterArt.ellipse(bx, h.y - 1.2, 2.6, 1.7, bread, 6.8))
			out.append(CharacterArt.px(int(floor(bx)) - 1, int(floor(h.y - 2.2)), _c("#f0c27a"), 6.9))
			out.append(CharacterArt.px(int(floor(bx)) + 1, int(floor(h.y - 2.2)), _c("#f0c27a"), 6.9))

# --- Animals and set pieces -----------------------------------------------

## Gristle seen head-on or from behind
static func _horse_end_on(back: bool, pose: Dictionary) -> Array:
	var out: Array = []
	var coat := CharacterArt.mat(_c("#7a4a2c"))
	var dark := CharacterArt.mat(_c("#2e1e16"), "hair")
	var hoof := CharacterArt.mat(_c("#3a2a22"), "leather")
	var leather := CharacterArt.mat(_c("#5a3622"), "leather")
	var blanket := CharacterArt.mat(_c("#6e2a24"))
	var br: float = pose.breathe * 0.5
	var y := -16.0 + float(pose.bob)
	# Legs step by lifting; diagonal pairs move together
	var lift_l := 2.0 if pose.frame == 2 else 0.0
	var lift_r := 2.0 if pose.frame == 4 else 0.0
	for leg in [[-4.6, lift_r, 0.5, -1], [4.6, lift_l, 0.5, -1], [-3.4, lift_l, 4.0, 0], [3.4, lift_r, 4.0, 0]]:
		var x: float = leg[0]
		var foot: float = -leg[1]
		var z: float = leg[2]
		out.append(CharacterArt.line(Vector2(x, y + 4.0), Vector2(x, foot - 1.5), 2.8, coat, z, {"tone": leg[3]}))
		out.append(CharacterArt.box(x - 1.5, foot - 2.0, x + 1.5, foot, hoof, z + 0.1, {"tone": leg[3]}))
	# Saddlebags, blanket and saddle over the barrel
	for side in [-1.0, 1.0]:
		out.append(CharacterArt.ellipse(side * 6.8, y + 0.5, 2.0, 3.6, leather, 1.6, {"tone": -1}))
	out.append(CharacterArt.ellipse(0.0, y - 2.0, 7.2, 5.6, blanket, 1.5))
	if back:
		out.append(CharacterArt.ellipse(0.0, y - 7.2, 3.8, 2.0, leather, 1.7))
		# Neck and head beyond the saddle, then the rump and tail nearest us
		out.append(CharacterArt.line(Vector2(0, y - 5.0), Vector2(0, y - 12.0 + br), 5.0, coat, 1.0))
		out.append(CharacterArt.ellipse(0.0, y - 13.0 + br, 2.9, 2.8, coat, 1.1))
		out.append(CharacterArt.line(Vector2(0, y - 7.0), Vector2(0, y - 14.5 + br), 2.0, dark, 1.3))
		out.append(CharacterArt.ellipse(0.0, y + 0.8, 6.4, 6.2, coat, 4.5))
		out.append(CharacterArt.line(Vector2(0, y - 3.0), Vector2(float(pose.stride) * 0.4, y + 9.0 + br), 3.2, dark, 5.5))
	else:
		# Chest, then the long face hanging in front of it
		out.append(CharacterArt.ellipse(0.0, y + 0.6, 5.8, 6.2, coat, 4.5))
		out.append(CharacterArt.line(Vector2(0, y - 2.0), Vector2(0, y - 9.0 + br), 7.5, coat, 5.0, {"tone": -1}))
		out.append(CharacterArt.taper(0.0, y - 13.5 + br, 4.0, y - 0.5 + br, 2.6, coat, 6.0))
		out.append(CharacterArt.ellipse(0.0, y - 0.2 + br, 3.2, 2.4, CharacterArt.mat(_c("#5a3622")), 6.2))
		out.append(CharacterArt.box(-3.2, y - 5.0 + br, 3.2, y - 4.0 + br, leather, 6.3, {"flat": true}))
		out.append(CharacterArt.line(Vector2(0, y - 14.0 + br), Vector2(0, y - 10.5 + br), 2.0, dark, 6.4))
		var eye_y := int(floor(y - 9.0 + br))
		var nose_y := int(floor(y + 0.0 + br))
		for x in [-3, 2]:
			out.append(CharacterArt.px(x, eye_y, _c("#120c0c"), 9))
		for x in [-2, 1]:
			out.append(CharacterArt.px(x, nose_y, _c("#2a1812"), 9))
	for side in [-1.0, 1.0]:
		out.append(CharacterArt.taper(side * 2.4, y - 17.0 + br, 0.4, y - 13.0 + br, 1.2, coat, 1.2 if back else 5.9))
	return out

static func _horse(row: int, pose: Dictionary) -> Array:
	# Gristle: a brown cob
	if row != CharacterArt.ROW_SIDE:
		return _horse_end_on(row == CharacterArt.ROW_UP, pose)
	var out: Array = []
	var coat := CharacterArt.mat(_c("#7a4a2c"))
	var dark := CharacterArt.mat(_c("#2e1e16"), "hair")
	var hoof := CharacterArt.mat(_c("#3a2a22"), "leather")
	var leather := CharacterArt.mat(_c("#5a3622"), "leather")
	var blanket := CharacterArt.mat(_c("#6e2a24"))
	var f: int = pose.frame
	var bob: float = pose.bob
	var br: float = pose.breathe * 0.5
	var y := -16.0 + bob
	# Leg swing per walk frame, front and hind pairs out of phase
	var sw := 0.0
	match f:
		2: sw = 2.0
		4: sw = -2.0
	# Far legs, darker and behind
	for leg in [[-8.5, -sw], [6.5, sw]]:
		var x: float = leg[0]
		out.append(CharacterArt.line(Vector2(x, y + 3.0), Vector2(x + leg[1] * 0.6, -1.5), 2.6, coat, 0.5, {"tone": -1}))
		out.append(CharacterArt.box(x + leg[1] * 0.6 - 1.3, -2.0, x + leg[1] * 0.6 + 1.5, 0.0, hoof, 0.6, {"tone": -1}))
	# Tail
	out.append(CharacterArt.line(Vector2(-12.0, y - 3.0), Vector2(-14.5, y + 8.0 + br), 3.0, dark, 1.0))
	# Body
	out.append(CharacterArt.ellipse(-1.0, y, 11.5, 5.6, coat, 2.0))
	out.append(CharacterArt.ellipse(-8.0, y - 0.5, 5.0, 5.4, coat, 2.1))
	out.append(CharacterArt.ellipse(6.5, y - 0.8, 5.0, 5.6, coat, 2.1))
	# Neck and head
	out.append(CharacterArt.line(Vector2(7.5, y - 2.5), Vector2(11.5, y - 10.0 + br), 5.4, coat, 2.5))
	out.append(CharacterArt.line(Vector2(11.5, y - 11.5 + br), Vector2(16.5, y - 6.5 + br), 4.4, coat, 2.6))
	out.append(CharacterArt.ellipse(17.0, y - 6.0 + br, 2.2, 1.9, CharacterArt.mat(_c("#5a3622")), 2.7))
	out.append(CharacterArt.taper(11.0, y - 15.5 + br, 0.3, y - 12.0 + br, 1.2, coat, 2.55))
	# Mane
	out.append(CharacterArt.line(Vector2(6.5, y - 5.0), Vector2(10.5, y - 13.0 + br), 2.2, dark, 2.8))
	# Eye and bridle
	out.append(CharacterArt.px(13, int(floor(y - 10.0 + br)), _c("#120c0c"), 9))
	out.append(CharacterArt.line(Vector2(12.5, y - 9.0 + br), Vector2(16.5, y - 6.0 + br), 0.8, leather, 2.9, {"flat": true}))
	# Saddle blanket, saddle, and the empty saddlebag
	out.append(CharacterArt.box(-5.0, y - 5.2, 3.5, y + 1.5, blanket, 3.0))
	out.append(CharacterArt.ellipse(-0.8, y - 5.0, 4.4, 1.9, leather, 3.2))
	out.append(CharacterArt.box(-4.5, y - 3.0, -1.0, y + 3.5, leather, 3.3, {"tone": -1}))
	# Near legs
	for leg in [[-6.5, sw], [8.5, -sw]]:
		var x: float = leg[0]
		out.append(CharacterArt.line(Vector2(x, y + 3.0), Vector2(x + leg[1] * 0.6, -1.5), 2.8, coat, 4.0))
		out.append(CharacterArt.box(x + leg[1] * 0.6 - 1.4, -2.0, x + leg[1] * 0.6 + 1.6, 0.0, hoof, 4.1))
	return out

static func _crow(pose: Dictionary) -> Array:
	var out: Array = []
	var black := CharacterArt.mat(_c("#262838"), "hair")
	var beak := CharacterArt.mat(_c("#5a5448"), "metal")
	var f: int = pose.frame
	var hop := -1.0 if f == 3 or f == 5 else 0.0
	var peck := 1.5 if f == 1 else 0.0
	out.append(CharacterArt.line(Vector2(-2.5, -4.0 + hop), Vector2(-6.0, -3.0 + hop), 2.0, black, 1.0))
	out.append(CharacterArt.ellipse(0.0, -4.0 + hop, 3.4, 2.6, black, 2.0))
	out.append(CharacterArt.ellipse(2.8, -6.2 + hop + peck, 2.0, 1.8, black, 3.0))
	out.append(CharacterArt.line(Vector2(4.4, -6.2 + hop + peck), Vector2(6.4, -5.6 + hop + peck), 1.0, beak, 3.1))
	out.append(CharacterArt.px(3, int(floor(-6.8 + hop + peck)), _c("#d8c070"), 9))
	out.append(CharacterArt.px(-1, -2 + int(hop), _c("#4a4438"), 0.5))
	out.append(CharacterArt.px(1, -2 + int(hop), _c("#4a4438"), 0.5))
	return out

static func _sick_man(pose: Dictionary, skin_c: Color = Color("#cdb092"), hair_c: Color = Color("#4a3a2c"), blanket_c: Color = Color("#8e8676")) -> Array:
	# Lying on a straw pallet under a blanket; the blanket rises as he breathes
	var out: Array = []
	var straw := CharacterArt.mat(_c("#a88a4a"))
	var skin := CharacterArt.mat(skin_c, "skin")
	var hair := CharacterArt.mat(hair_c, "hair")
	var blanket := CharacterArt.mat(blanket_c)
	var br: float = 0.6 if pose.frame == 1 else 0.0
	out.append(CharacterArt.box(-18.0, -4.0, 18.0, 0.0, straw, 1.0, {"pattern": "weave"}))
	out.append(CharacterArt.ellipse(-12.5, -5.0, 4.0, 2.0, CharacterArt.mat(_c("#d6cdb6")), 2.0))
	out.append(CharacterArt.ellipse(-12.0, -8.0, 3.6, 3.4, skin, 3.0))
	out.append(CharacterArt.ellipse(-13.4, -9.0, 2.8, 2.8, hair, 3.1, {"clip": [-99, -99, -12.4, 99]}))
	out.append(CharacterArt.ellipse(3.0, -6.4 - br, 13.0, 3.2 + br, blanket, 4.0))
	out.append(CharacterArt.line(Vector2(-6.0, -8.5 - br), Vector2(1.0, -8.0 - br), 1.8, skin, 4.5))
	out.append(CharacterArt.px(-11, -9, _c("#3a2a28"), 9))
	out.append(CharacterArt.px(-10, -9, _c("#3a2a28"), 9))
	out.append(CharacterArt.px(-11, -6, _c("#4a2630"), 9))
	return out
