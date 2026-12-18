class_name KitFigure3D
extends RefCounted

## Elara, Osric and Perrin as skinned, animated models, put together from Quaternius's
## Universal Base Characters and Modular Character Outfits - Fantasy (CC0; see
## assets/models/quaternius). Both kits are rigged to the Universal Animation Library's
## skeleton, so Aldric's clips (RiggedFigure3D._library()) drive them as they are.
##
## A figure is an outfit (its own skeleton: the outfits are cut for slightly different
## proportions from the base bodies) wearing the base body's head, eyes and brows, a
## hairstyle, and what the kits don't have: Elara's robe and Osric's cassock (skirts
## skinned to the hips and legs), his collar and cross, their staff and spear. The kits'
## painted textures are recoloured to each character's colours (kit_cloth.gdshader).
##
## In the game through RiggedFigure3D (a design whose "rig" names a "kit"); the
## lineup beside Aldric: tools/preview/KitPreview.tscn.

const Q := "res://assets/models/quaternius/"
const SHADER := preload("res://scripts/art/kit_cloth.gdshader")

## Meshes cut or built for a look (head and hands, tonsured hair, robe), made once a run
static var _made := {}
## Held while a model is built: warm() builds on a worker thread (AreaView3D._build_ahead)
## while an area may be building its people on the main one, and they share _made and the
## kit's loaded scenes
static var _lock := Mutex.new()
## While warm() builds: no materials, nothing in the hands. A material made on the worker
## thread leaves the renderer holding a dead one ("material is null" errors) once freed.
static var _bare := false

static func _once(key: String, make: Callable) -> Mesh:
	if not _made.has(key):
		_made[key] = make.call()
	return _made[key]

## A recolour slot: pixels of this hue (0-1, half-width; over 0.5 any hue), saturation
## and brightness become `to`, at the texture's typical brightness there `ref`
static func _slot(hue: float, width: float, sat: Vector2, val: Vector2, to: Color, ref: float) -> Dictionary:
	return {"pick": Vector4(hue, width, sat.x, sat.y), "range": val, "to": to, "ref": ref}

static func looks() -> Dictionary:
	return {
		"elara": {
			# A young woman. Long auburn hair going white in streaks, a white gown, a staff that glows.
			"outfit": "Female_Peasant", "base": "Superhero_Female", "neck_cut": 1.46,
			"hide": ["Female_Peasant_Legs", "Female_Peasant_Feet"],
			"scale": 0.96,
			"skin": Color("#f2c7a5"), "eyes": Color("#3f74c9"),
			"hair": "Hair_Long", "hair_c": Color("#a8461f"), "streak": Color("#efe6d8"),
			"brows": Color("#7a3a1e"),
			"cloth": [
				# All of it white: the dark corset and cuffs a shade softer than the blouse
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 0.36), Color("#dedad2"), 0.22),
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.36, 1.0), Color("#f4f1ea"), 0.6),
			],
			"robe": {"color": Color("#f2efe8"), "top": 1.02, "hem": 0.05, "waist": 0.15, "flare": 0.3},
			"weapon": "staff",
		},
		"osric": {
			# Father Osric: black cassock, white collar, tonsure, eyes like coals.
			"outfit": "Male_Peasant", "base": "Superhero_Male", "neck_cut": 1.5,
			"hide": ["Male_Peasant_Legs", "Male_Peasant_Feet"],
			"scale": 1.03,
			"skin": Color("#ead2bf"), "eyes": Color("#ff3a24"), "glow_eyes": true,
			"hair": "Hair_Buzzed", "hair_c": Color("#8a847c"), "tonsure": true,
			"brows": Color("#6a6460"),
			"cloth": [
				# Everything he wears goes black, keeping its folds
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 1.0), Color("#2a2630"), 0.65),
			],
			"robe": {"color": Color("#221e28"), "top": 1.05, "hem": 0.04, "waist": 0.17, "flare": 0.26},
			"collar": Color("#eeeae0"), "cross": Color("#b8923e"),
		},
		"perrin": {
			# A bridge guard in a quilted coat too big for her, cropped dark hair, a spear.
			"outfit": "Female_Ranger", "base": "Superhero_Female", "neck_cut": 1.46,
			"hide": ["Female_Ranger_Head_Hood", "Female_Ranger_Acc_Pauldrons"],
			"scale": 0.97,
			"skin": Color("#c98f68"), "eyes": Color("#3a2a20"),
			"hair": "Hair_SimpleParted", "hair_c": Color("#33241f"),
			"brows": Color("#2c1f1a"),
			"cloth": [
				# The bright green jerkin: the guard's blue coat
				_slot(0.29, 0.1, Vector2(0.25, 1.0), Vector2(0.25, 1.0), Color("#3d5f8e"), 0.55),
				# The dark green breeches and sleeves: grey
				_slot(0.37, 0.09, Vector2(0.25, 1.0), Vector2(0.0, 0.34), Color("#4b4a52"), 0.2),
			],
			"weapon": "spear",
		},
		# --- Chapter 1's people -------------------------------------------------
		"brigand": {
			"skin_ref": 0.74,
			# The Hungry Brigand: hooded, bearded, a woodsman's axe.
			"outfit": "Male_Ranger", "base": "Superhero_Male", "neck_cut": 1.5,
			"hide": ["Male_Ranger_Acc_Pauldron"],
			"scale": 1.0,
			"skin": Color("#c48c6c"), "eyes": Color("#1e1412"),
			"hair": "", "beard": "Hair_Beard", "beard_c": Color("#3a2618"),
			"brows": Color("#3a2618"),
			"cloth": [
				# The green hood and jerkin: rust and brown
				_slot(0.29, 0.1, Vector2(0.25, 1.0), Vector2(0.25, 1.0), Color("#7a3a22"), 0.55),
				_slot(0.37, 0.09, Vector2(0.25, 1.0), Vector2(0.0, 0.34), Color("#4a3a2c"), 0.2),
			],
			"weapon": "axe",
		},
		"brigand2": {
			"skin_ref": 0.74,
			# The Thin Brigand: bareheaded, cropped hair, a boar spear.
			"outfit": "Male_Peasant", "base": "Superhero_Male", "neck_cut": 1.5,
			"scale": 1.04,
			"skin": Color("#d4a080"), "eyes": Color("#1e1412"),
			"hair": "Hair_Buzzed", "hair_c": Color("#3b3226"),
			"brows": Color("#2e2418"),
			"cloth": [
				# The cream shirt: a dirty olive one; the rest dark and worn
				_slot(0.1, 0.9, Vector2(0.0, 0.42), Vector2(0.42, 1.0), Color("#6b6a3a"), 0.6),
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 0.42), Color("#3c3a30"), 0.22),
			],
			"weapon": "spear",
		},
		"woman": {
			"skin_ref": 0.74,
			# Maud: an older village woman in a wimple, apron over a russet wool dress.
			"outfit": "Female_Peasant", "base": "Superhero_Female", "neck_cut": 1.46,
			"hide": ["Female_Peasant_Legs", "Female_Peasant_Feet"],
			"scale": 0.95,
			"skin": Color("#e0ae8e"), "eyes": Color("#3a2a20"),
			"hair": "", "brows": Color("#6a5a50"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.36, 1.0), Color("#6e5040"), 0.6),
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 0.36), Color("#46342a"), 0.22),
			],
			# The wimple: the ranger's hood, in linen
			"extras": [["Female_Ranger", "Female_Ranger_Head_Hood",
				[_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 1.0), Color("#ebe4d2"), 0.5)]]],
			"robe": {"color": Color("#5e4436"), "top": 1.02, "hem": 0.05, "waist": 0.15, "flare": 0.28},
			"apron": {"color": Color("#cfc4a6"), "top": 1.04, "hem": 0.22, "waist": 0.17, "flare": 0.3, "arc": 0.3},
		},
		"gravedigger": {
			"skin_ref": 0.74,
			# The gravedigger: grey cropped hair, earth-stained clothes, a spade.
			"outfit": "Male_Peasant", "base": "Superhero_Male", "neck_cut": 1.5,
			"scale": 0.98,
			"skin": Color("#c99878"), "eyes": Color("#1e1412"),
			"hair": "Hair_Buzzed", "hair_c": Color("#8a8478"),
			"brows": Color("#8a8478"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 0.42), Vector2(0.42, 1.0), Color("#6a6650"), 0.6),
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 0.42), Color("#4a4236"), 0.22),
			],
			"apron": {"color": Color("#6e4c30"), "top": 1.3, "hem": 0.5, "waist": 0.2, "flare": 0.24, "arc": 0.28, "chest": true},
			"weapon": "spade",
		},
		"boy": {
			"skin_ref": 0.74,
			# Wat: a small boy with straw hair, carrying the bread.
			"outfit": "Male_Peasant", "base": "Superhero_Male", "neck_cut": 1.5,
			"scale": 0.62, "head_scale": 1.42,
			"skin": Color("#f0c09c"), "eyes": Color("#2a1d1a"),
			"hair": "Hair_SimpleParted", "hair_c": Color("#d6a84a"),
			"brows": Color("#a07a3a"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 0.42), Vector2(0.42, 1.0), Color("#5e7a44"), 0.6),
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 0.42), Color("#6a4a2a"), 0.22),
			],
			"weapon": "bread",
		},
		"sick_man": {
			"skin_ref": 0.74,
			# A man with the sickness, lying on a pallet in the chapel under a blanket.
			"outfit": "Male_Peasant", "base": "Superhero_Male", "neck_cut": 1.5,
			"scale": 1.0,
			"hide": ["Male_Peasant_Legs", "Male_Peasant_Feet"],
			"skin": Color("#cdb092"), "eyes": Color("#2a1d1a"),
			"hair": "Hair_SimpleParted", "hair_c": Color("#4a3a2c"),
			"brows": Color("#4a3a2c"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 1.0), Color("#a8a090"), 0.45),
			],
			"lying": {"blanket": Color("#8e8676"), "pallet": Color("#b39a64")},
		},
		# --- Chapter 2's people ---------------------------------------------------
		"deserter": {
			"skin_ref": 0.74,
			# The Sergeant: a mail hood, a stained red coat, a sword.
			"outfit": "Male_Ranger", "base": "Superhero_Male", "neck_cut": 1.5,
			"hide": ["Male_Ranger_Acc_Pauldron"],
			"scale": 1.02,
			"skin": Color("#cf9a78"), "eyes": Color("#1e1412"),
			"hair": "", "beard": "Hair_Beard", "beard_c": Color("#3a2a20"),
			"brows": Color("#3a2a20"),
			"cloth": [
				# The hood goes mail-grey, the jerkin a stained red, the rest dark
				_slot(0.29, 0.1, Vector2(0.25, 1.0), Vector2(0.25, 1.0), Color("#6e2c24"), 0.55),
				_slot(0.37, 0.09, Vector2(0.25, 1.0), Vector2(0.0, 0.34), Color("#3c3a36"), 0.2),
			],
			"weapon": "sword",
		},
		"deserter_axe": {
			"skin_ref": 0.74,
			# A hooded deserter with a ginger beard and an axe.
			"outfit": "Male_Ranger", "base": "Superhero_Male", "neck_cut": 1.5,
			"hide": ["Male_Ranger_Acc_Pauldron"],
			"scale": 1.05,
			"skin": Color("#b98260"), "eyes": Color("#1e1412"),
			"hair": "", "beard": "Hair_Beard", "beard_c": Color("#8a4a24"),
			"brows": Color("#7a4020"),
			"cloth": [
				_slot(0.29, 0.1, Vector2(0.25, 1.0), Vector2(0.25, 1.0), Color("#5a2a26"), 0.55),
				_slot(0.37, 0.09, Vector2(0.25, 1.0), Vector2(0.0, 0.34), Color("#3c3a36"), 0.2),
			],
			"weapon": "axe",
		},
		"deserter_bow": {
			"skin_ref": 0.74,
			# A thin deserter in a felt cap with a crossbow.
			"outfit": "Male_Peasant", "base": "Superhero_Male", "neck_cut": 1.5,
			"scale": 0.99,
			"skin": Color("#d8a684"), "eyes": Color("#1e1412"),
			"hair": "Hair_Buzzed", "hair_c": Color("#5a4630"),
			"brows": Color("#5a4630"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 0.42), Vector2(0.42, 1.0), Color("#7c3a2c"), 0.6),
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 0.42), Color("#3c3a36"), 0.22),
			],
			"cap": Color("#3a2a28"),
			"weapon": "crossbow",
		},
		"held": {
			"skin_ref": 0.74,
			# One of the held: everyday clothes, waxen skin, lantern light in the eyes.
			"outfit": "Male_Peasant", "base": "Superhero_Male", "neck_cut": 1.5,
			"scale": 0.99,
			"skin": Color("#b9b79a"), "eyes": Color("#ffcf6a"), "glow_eyes": true,
			"hair": "Hair_Buzzed", "hair_c": Color("#5c5646"),
			"brows": Color("#6a6450"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 0.42), Vector2(0.42, 1.0), Color("#8a7f68"), 0.6),
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 0.42), Color("#4a4a4a"), 0.22),
			],
			"moves": "risen",
		},
		"held_f": {
			"skin_ref": 0.74,
			"outfit": "Female_Peasant", "base": "Superhero_Female", "neck_cut": 1.46,
			"hide": ["Female_Peasant_Legs", "Female_Peasant_Feet"],
			"scale": 0.95,
			"skin": Color("#b9b79a"), "eyes": Color("#ffcf6a"), "glow_eyes": true,
			"hair": "Hair_Long", "hair_c": Color("#5c5646"),
			"brows": Color("#6a6450"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.36, 1.0), Color("#8a7f68"), 0.6),
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 0.36), Color("#5a5040"), 0.22),
			],
			"robe": {"color": Color("#746a56"), "top": 1.02, "hem": 0.12, "waist": 0.15, "flare": 0.26,
				"ragged": 0.08},
			"moves": "risen",
		},
		"tollkeeper": {
			"skin_ref": 0.74,
			# Corwin: grey-bearded, a long river-green coat, a boathook.
			"outfit": "Male_Peasant", "base": "Superhero_Male", "neck_cut": 1.5,
			"hide": ["Male_Peasant_Legs", "Male_Peasant_Feet"],
			"scale": 1.02,
			"skin": Color("#c9a080"), "eyes": Color("#2a1d1a"),
			"hair": "Hair_Buzzed", "hair_c": Color("#8c867a"),
			"beard": "Hair_Beard", "beard_c": Color("#9a9488"),
			"brows": Color("#8c867a"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 1.0), Color("#2f5a52"), 0.55),
			],
			"robe": {"color": Color("#2f5a52"), "top": 1.04, "hem": 0.05, "waist": 0.17, "flare": 0.24},
			"weapon": "boathook",
		},
		"baker": {
			"skin_ref": 0.74,
			"outfit": "Male_Peasant", "base": "Superhero_Male", "neck_cut": 1.5,
			"scale": 1.0,
			"skin": Color("#e0a884"), "eyes": Color("#2a1d1a"),
			"hair": "Hair_Buzzed", "hair_c": Color("#7a5030"),
			"brows": Color("#7a5030"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 0.42), Vector2(0.42, 1.0), Color("#b5653c"), 0.6),
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 0.42), Color("#5a4a3a"), 0.22),
			],
			"cap": Color("#efe8d8"),
			"apron": {"color": Color("#f0e8d6"), "top": 1.3, "hem": 0.5, "waist": 0.2, "flare": 0.24, "arc": 0.28, "chest": true},
			"weapon": "bread",
		},
		"physician": {
			"skin_ref": 0.74,
			# Master Aylward: a long oxblood gown, a black hood.
			"outfit": "Male_Peasant", "base": "Superhero_Male", "neck_cut": 1.5,
			"hide": ["Male_Peasant_Legs", "Male_Peasant_Feet"],
			"scale": 1.05,
			"skin": Color("#e2bd9e"), "eyes": Color("#2a1d1a"),
			"hair": "", "brows": Color("#b0aaa0"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 1.0), Color("#7a2430"), 0.6),
			],
			"extras": [["Male_Ranger", "Male_Ranger_Head_Hood",
				[_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 1.0), Color("#26222a"), 0.5),
				_slot(0.29, 0.5, Vector2(0.0, 1.0), Vector2(0.0, 1.0), Color("#26222a"), 0.5)]]],
			"robe": {"color": Color("#7a2430"), "top": 1.05, "hem": 0.04, "waist": 0.17, "flare": 0.26},
		},
		"agnes": {
			"skin_ref": 0.74,
			# Agnes: brown hair down, a moss-green dress, an apron.
			"outfit": "Female_Peasant", "base": "Superhero_Female", "neck_cut": 1.46,
			"hide": ["Female_Peasant_Legs", "Female_Peasant_Feet"],
			"scale": 0.96,
			"skin": Color("#e4b592"), "eyes": Color("#3a4a2a"),
			"hair": "Hair_Long", "hair_c": Color("#5e3e28"),
			"brows": Color("#4e3422"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.36, 1.0), Color("#5f7248"), 0.6),
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 0.36), Color("#3e4a30"), 0.22),
			],
			"robe": {"color": Color("#5f7248"), "top": 1.02, "hem": 0.05, "waist": 0.15, "flare": 0.28},
			"apron": {"color": Color("#d8ccb0"), "top": 1.04, "hem": 0.22, "waist": 0.17, "flare": 0.3, "arc": 0.3},
		},
		"merchant": {
			"skin_ref": 0.74,
			# A merchant: a red hood, a dark beard, a long blue gown with a gold belt.
			"outfit": "Male_Peasant", "base": "Superhero_Male", "neck_cut": 1.5,
			"hide": ["Male_Peasant_Legs", "Male_Peasant_Feet"],
			"scale": 1.0,
			"skin": Color("#b07a54"), "eyes": Color("#1e1412"),
			"hair": "", "beard": "Hair_Beard", "beard_c": Color("#241a18"),
			"brows": Color("#241a18"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 1.0), Color("#2f4a7a"), 0.6),
			],
			"extras": [["Male_Ranger", "Male_Ranger_Head_Hood",
				[_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 1.0), Color("#a3342c"), 0.5),
				_slot(0.29, 0.5, Vector2(0.0, 1.0), Vector2(0.0, 1.0), Color("#a3342c"), 0.5)]]],
			"robe": {"color": Color("#2f4a7a"), "top": 1.04, "hem": 0.05, "waist": 0.17, "flare": 0.26},
		},
		"sick_girl": {
			"skin_ref": 0.74,
			# Linnet, Corwin's daughter, lying on a pallet under a blanket.
			"outfit": "Female_Peasant", "base": "Superhero_Female", "neck_cut": 1.46,
			"scale": 0.8,
			"hide": ["Female_Peasant_Legs", "Female_Peasant_Feet"],
			"skin": Color("#d8c0a4"), "eyes": Color("#2a1d1a"),
			"hair": "Hair_Long", "hair_c": Color("#7a5a38"),
			"brows": Color("#5a4228"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 1.0), Color("#c8c0ae"), 0.45),
			],
			"lying": {"blanket": Color("#6e7a8a"), "pallet": Color("#b39a64")},
		},
		"risen": {
			# The dead, walking: grave-pale skin, a torn shroud, arms reaching.
			"outfit": "Male_Peasant", "base": "Superhero_Male", "neck_cut": 1.5,
			"scale": 1.0,
			"skin": Color("#8f9e86"), "eyes": Color("#0b0909"),
			"hair": "Hair_Buzzed", "hair_c": Color("#4a4838"),
			"brows": Color("#3a3a30"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.42, 1.0), Color("#a39c86"), 0.6),
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 0.42), Color("#8c8572"), 0.22),
			],
			"robe": {"color": Color("#b5ae98"), "top": 1.02, "hem": 0.48, "waist": 0.18, "flare": 0.26,
				"ragged": 0.16, "follow": 0.95},
			"moves": "risen",
		},
		"risen_f": {
			"outfit": "Female_Peasant", "base": "Superhero_Female", "neck_cut": 1.46,
			"scale": 0.97,
			"skin": Color("#8f9e86"), "eyes": Color("#0b0909"),
			"hair": "Hair_Long", "hair_c": Color("#3c3a2e"),
			"brows": Color("#3a3a30"),
			"cloth": [
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.42, 1.0), Color("#a39c86"), 0.6),
				_slot(0.1, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 0.42), Color("#8c8572"), 0.22),
			],
			"robe": {"color": Color("#b5ae98"), "top": 1.0, "hem": 0.48, "waist": 0.17, "flare": 0.26,
				"ragged": 0.16, "follow": 0.95},
			"moves": "risen",
		},
	}

static var _warm := false

## Load and cut everything the figures use (each takes the best part of a second the
## first time, then a millisecond), off the main thread: the title screen starts it
## (AreaView3D asks again, in case). Bare: the meshes and scenes, no materials (_bare).
static func warm() -> void:
	_lock.lock()
	var done := _warm
	_warm = true
	_lock.unlock()
	if done:
		return
	RiggedFigure3D._library()
	for id in looks():
		_lock.lock()
		_bare = true
		var m := _model(id, {})
		_bare = false
		_lock.unlock()
		m.free()

## Standing height, metres (the base body's, at the look's scale)
static func height(id: String) -> float:
	var look: Dictionary = looks()[id]
	return (1.81 if look.base == "Superhero_Male" else 1.77) * float(look.get("scale", 1.0))

## The figure for the preview: the model (below) at its scale, with an AnimationPlayer
## (meta "ap") playing the library's clips. Stands at the origin facing +Z, 1 unit = 1 m.
static func build(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = id
	var body := model(id)
	root.add_child(body)
	root.scale = Vector3.ONE * float(looks()[id].get("scale", 1.0))
	var ap := AnimationPlayer.new()
	body.add_child(ap)
	ap.root_node = NodePath("..")
	ap.add_animation_library("", RiggedFigure3D._library())
	ap.playback_default_blend_time = 0.15
	ap.play("Idle")
	root.set_meta("ap", ap)
	return root

## The model, unscaled and not animated: an outfit with its skeleton (Armature/Skeleton3D,
## the library's clips' paths), head, hair and extras. What's in the hand follows the
## design `cfg` (its "weapon", "wood", "orb", "steel": a party member's gear), else the
## look's own. A staff's orb is meta "orb".
static func model(id: String, cfg: Dictionary = {}) -> Node3D:
	_lock.lock()
	var body := _model(id, cfg)
	_lock.unlock()
	return body

static func _model(id: String, cfg: Dictionary) -> Node3D:
	var look: Dictionary = looks()[id]
	var body: Node3D = (RiggedFigure3D.kept(Q + "outfits/%s.gltf" % look.outfit) as PackedScene).instantiate()
	body.name = id
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	for mi in body.find_children("*", "MeshInstance3D", true, false):
		if mi.name in look.get("hide", []):
			mi.free()
		else:
			_recolour(mi, look.cloth)

	var arms_end := 9.0
	for mi in body.find_children("*_Arms", "MeshInstance3D", true, false):
		arms_end = mi.mesh.get_aabb().end.x
	for extra in look.get("extras", []):
		var other: Node3D = (RiggedFigure3D.kept(Q + "outfits/%s.gltf" % extra[0]) as PackedScene).instantiate()
		var piece := other.find_child(extra[1], true, false) as MeshInstance3D
		_recolour(piece, extra[2])
		_adopt(piece, sk)
		other.free()
	_head(sk, look, arms_end)
	if look.get("hair", "") != "":
		_hair(sk, look.hair, look.hair_c, look.get("streak", look.hair_c), look.get("tonsure", false))
	if look.has("beard"):
		_hair(sk, look.beard, look.beard_c, look.beard_c, false)
	if look.has("head_scale"):
		sk.set_bone_pose_scale(sk.find_bone("Head"), Vector3.ONE * float(look.head_scale))
	for key in ["robe", "apron"]:
		if look.has(key):
			sk.add_child(_robe(sk, look[key], id + "/" + key))
	if _bare:
		return body
	if look.has("collar"):
		_collar(sk, look)
	if look.has("cap"):
		_cap(sk, look.cap)
	if look.has("lying"):
		_pallet(body, look.lying)
	var weapon: String = cfg.get("weapon", look.get("weapon", ""))
	match weapon:
		"staff":
			body.set_meta("orb", _staff(sk, cfg))
		"spear":
			_spear(sk, cfg)
		"sword", "greatsword":
			_sword(sk)
		"axe":
			_axe(sk, cfg)
		"spade":
			_spade(sk)
		"bread":
			_bread(sk)
		"crossbow":
			_crossbow(sk)
		"boathook":
			_boathook(sk)
	return body

static func _mat(src: Material, slots: Array) -> ShaderMaterial:
	if _bare:
		return null
	var m := ShaderMaterial.new()
	m.shader = SHADER
	var s := src as BaseMaterial3D
	if s:
		m.set_shader_parameter("albedo_tex", s.albedo_texture)
		m.set_shader_parameter("tint", s.albedo_color)
		if s.normal_texture:
			m.set_shader_parameter("normal_tex", s.normal_texture)
			m.set_shader_parameter("has_normal", true)
		if s.roughness_texture:
			m.set_shader_parameter("orm_tex", s.roughness_texture)
			m.set_shader_parameter("has_orm", true)
	var picks := []
	var ranges := []
	var tos := []
	var refs := []
	for sl in slots:
		picks.append(sl.pick)
		ranges.append(sl.range)
		tos.append(sl.to)
		refs.append(sl.ref)
	while picks.size() < 4:
		picks.append(Vector4.ZERO)
		ranges.append(Vector2.ZERO)
		tos.append(Color.BLACK)
		refs.append(1.0)
	m.set_shader_parameter("slots", slots.size())
	m.set_shader_parameter("pick", picks)
	m.set_shader_parameter("range", ranges)
	m.set_shader_parameter("to", tos)
	m.set_shader_parameter("ref", refs)
	return m

static func _recolour(mi: MeshInstance3D, slots: Array) -> void:
	for i in mi.mesh.get_surface_count():
		var src := mi.get_active_material(i)
		var name := String(src.resource_name).to_lower() if src else ""
		if "skin" in name or "body" in name:
			continue                       # bare arms: the skin tint, below
		mi.set_surface_override_material(i, _mat(src, slots))

## Move a kit mesh onto the figure's skeleton (its skin binds by bone name)
static func _adopt(mi: MeshInstance3D, sk: Skeleton3D) -> void:
	var skin := mi.skin
	mi.owner = null
	mi.get_parent().remove_child(mi)
	mi.transform = Transform3D.IDENTITY
	sk.add_child(mi)
	mi.skin = skin
	mi.skeleton = mi.get_path_to(sk)

## The base body's head, eyes and brows on the outfit's skeleton
static func _head(sk: Skeleton3D, look: Dictionary, arms_end: float) -> void:
	var base: Node3D = (RiggedFigure3D.kept(Q + "base/%s_FullBody.gltf" % look.base) as PackedScene).instantiate()
	var skin_slot := [_slot(0.0, 0.9, Vector2(0.0, 1.0), Vector2(0.0, 1.0), look.skin, look.get("skin_ref", 0.85))]
	for mi in base.find_children("*", "MeshInstance3D", true, false):
		var n := String(mi.name).to_lower()
		if n == "eyes":
			var em := _mat(mi.get_active_material(0), [_slot(0.0, 0.9, Vector2(0.3, 1.0), Vector2(0.0, 1.0), look.eyes, 0.45)])
			if em and look.get("glow_eyes", false):
				em.set_shader_parameter("emission", Color(look.eyes) * 1.6)
			mi.set_surface_override_material(0, em)
			_adopt(mi, sk)
		elif n == "eyebrows":
			if not _bare:
				var bm := StandardMaterial3D.new()
				bm.albedo_color = look.brows
				bm.roughness = 0.9
				if mi.get_active_material(0) is BaseMaterial3D:
					bm.albedo_texture = (mi.get_active_material(0) as BaseMaterial3D).albedo_texture
					bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mi.set_surface_override_material(0, bm)
			_adopt(mi, sk)
		else:
			var bsk: Skeleton3D = base.find_children("*", "Skeleton3D", true, false)[0]
			var wrist := minf(absf(bsk.get_bone_global_rest(bsk.find_bone("hand_r")).origin.x) - 0.035, arms_end - 0.03)
			var whole: Mesh = mi.mesh
			mi.mesh = _once("%s/%s/%s" % [look.base, look.neck_cut, wrist], func(): return _above(whole, float(look.neck_cut), wrist))
			for i in mi.mesh.get_surface_count():
				mi.set_surface_override_material(i, _mat(mi.mesh.surface_get_material(i), skin_slot))
			_adopt(mi, sk)
	base.free()

## Of a whole body (at rest, a T pose), only the head and neck, above a height, and
## the hands, out past the wrists (the outfits stop at the wrist)
static func _above(mesh: Mesh, cut: float, wrist: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var c := (vs[idx[t]] + vs[idx[t + 1]] + vs[idx[t + 2]]) / 3.0
			if (c.y >= cut and absf(c.x) < 0.12) or absf(c.x) >= wrist:
				kept.append_array([idx[t], idx[t + 1], idx[t + 2]])
		if kept.is_empty():
			continue
		arr[Mesh.ARRAY_INDEX] = kept
		for ci in range(Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM3 + 1):
			arr[ci] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mesh.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(si))
	return out

static func _hair(sk: Skeleton3D, style: String, colour: Color, streak: Color, tonsure: bool) -> void:
	var scene: Node3D = (RiggedFigure3D.kept(Q + "hair/%s.gltf" % style) as PackedScene).instantiate()
	var hm: ShaderMaterial = null if _bare else ShaderMaterial.new()
	if hm:
		hm.shader = _hair_shader()
		hm.set_shader_parameter("hair", colour)
		hm.set_shader_parameter("streak", streak)
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		if tonsure:
			var full: Mesh = mi.mesh
			mi.mesh = _once("tonsure/" + style, func(): return _tonsure(full))
		var src := mi.get_active_material(0) as BaseMaterial3D
		if hm and src and src.albedo_texture:
			hm.set_shader_parameter("tex", src.albedo_texture)
			hm.set_shader_parameter("has_tex", true)
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, hm)
		if mi.skin:
			_adopt(mi, sk)
		else:
			# Placed at the head bone's rest: follow the head
			var at := BoneAttachment3D.new()
			at.bone_name = "Head"
			sk.add_child(at)
			var rest := sk.get_bone_global_rest(sk.find_bone("Head"))
			mi.owner = null
			mi.get_parent().remove_child(mi)
			at.add_child(mi)
			mi.transform = rest.affine_inverse()
	scene.free()

static var _hair_sh: Shader
static func _hair_shader() -> Shader:
	if _hair_sh == null:
		_hair_sh = Shader.new()
		_hair_sh.code = """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 hair : source_color;
uniform vec4 streak : source_color;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform bool has_tex = false;
uniform vec3 flash = vec3(0.0);
uniform float fade = 1.0;
void fragment() {
	if (fade < 0.999 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) > fade) {
		discard;
	}
	EMISSION = flash;
	float shade = has_tex ? dot(texture(tex, UV).rgb, vec3(0.333)) : 0.8;
	// Streaks: a few bands of the hair cards gone white
	float band = smoothstep(0.86, 0.9, fract(UV.x * 5.0 + 0.3)) * (1.0 - smoothstep(0.96, 1.0, fract(UV.x * 5.0 + 0.3)));
	vec3 c = mix(hair.rgb, streak.rgb, band);
	ALBEDO = c * (0.55 + 0.6 * shade);
	ROUGHNESS = 0.75;
	SPECULAR = 0.35;
	if (has_tex) { ALPHA_SCISSOR_THRESHOLD = 0.4; ALPHA = texture(tex, UV).a; }
}
"""
	return _hair_sh

## Cut the crown out of a short haircut: a monk's tonsure
static func _tonsure(mesh: Mesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	var aabb := mesh.get_aabb()
	var top := aabb.end.y
	var centre := aabb.get_center()
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var c := (vs[idx[t]] + vs[idx[t + 1]] + vs[idx[t + 2]]) / 3.0
			var off := Vector2(c.x - centre.x, c.z - centre.z).length()
			if c.y > top - 0.055 and off < 0.075:
				continue
			kept.append_array([idx[t], idx[t + 1], idx[t + 2]])
		arr[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mesh.surface_get_format(si) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(si, mesh.surface_get_material(si))
	return out

## A long skirt (robe, cassock) from the waist to the ankles, skinned to the hips and
## legs: each side follows its leg more the lower it hangs, the middle between them
static func _robe(sk: Skeleton3D, r: Dictionary, id: String) -> MeshInstance3D:
	var mesh := _once("skirt/" + id, func(): return _robe_mesh(sk, r))
	var skin := Skin.new()
	for b in sk.get_bone_count():
		skin.add_named_bind(sk.get_bone_name(b), sk.get_bone_global_rest(b).affine_inverse())
	var mi := MeshInstance3D.new()
	mi.name = "Robe"
	mi.mesh = mesh
	mi.skin = skin
	# Its own material, for flash and fade (made here, not kept on the shared mesh: see _bare)
	if not _bare:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.92
		m.metallic_specular = 0.25
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		mi.set_surface_override_material(0, m)
	mi.ready.connect(func(): mi.skeleton = mi.get_path_to(sk))
	return mi

static func _robe_mesh(sk: Skeleton3D, r: Dictionary) -> ArrayMesh:
	const AROUND := 40
	const DOWN := 18
	var bones := {}
	for b in ["pelvis", "spine_02", "thigh_l", "thigh_r", "calf_l", "calf_r"]:
		bones[b] = sk.find_bone(b)
	var knee := sk.get_bone_global_rest(bones.calf_l).origin.y
	var hips := sk.get_bone_global_rest(bones.pelvis).origin.y
	# An apron goes only round the front: `arc` of the way round
	var arc: float = r.get("arc", 1.0)
	var ragged: float = r.get("ragged", 0.0)
	var top: float = r.top
	var hem: float = r.hem
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bs := PackedInt32Array()
	var ws := PackedFloat32Array()
	var cs := PackedColorArray()
	for j in DOWN + 1:
		var t := float(j) / DOWN
		var y := lerpf(top, hem, t)
		var rad: float = lerpf(r.waist, r.flare, pow(t, 0.8))
		for i in AROUND + 1:
			var a := TAU * arc * (float(i) / AROUND - 0.5) + (0.0 if arc < 1.0 else PI)
			# Deeper front to back over the hips, a little wider at the sides below
			var x := sin(a) * rad * (1.0 + 0.12 * t)
			var z := cos(a) * rad * (0.82 + 0.1 * t) + (0.025 if arc < 1.0 else 0.01)
			# A torn hem: tatters of different lengths
			var yy := y
			if ragged > 0.0:
				var tear := absf(sin(float(i % AROUND) * 12.9898) * 43758.5453)
				yy += ragged * (tear - floorf(tear)) * pow(t, 3.0)
			# Folds: shallow pleats, deeper toward the hem
			var fold := sin(a * 9.0) * 0.012 * t
			vs.append(Vector3(x * (1.0 + fold), yy, z * (1.0 + fold)))
			ns.append(Vector3(sin(a), 0.12, cos(a)).normalized())
			uvs.append(Vector2(float(i) / AROUND, t))
			cs.append(Color(r.color) if t < 0.94 or not r.has("hem_band") else Color(r.hem_band))
			var side := smoothstep(-0.35, 0.35, x / maxf(rad, 0.01))   # 0 right leg, 1 left
			var leg := smoothstep(0.08, 0.75, t) * lerpf(0.15, r.get("follow", 0.7), absf(side - 0.5) * 2.0)
			var calf := smoothstep(knee + 0.12, knee - 0.2, y) * 0.55
			var wl := {}
			# Above the hips (a shroud or a bib apron) it moves with the chest
			var chest := smoothstep(hips + 0.1, hips + 0.35, y) if r.get("chest", false) else 0.0
			wl[bones.pelvis] = (1.0 - leg) * (1.0 - chest)
			wl[bones.spine_02] = (1.0 - leg) * chest
			for s in [["l", side], ["r", 1.0 - side]]:
				var share: float = leg * s[1]
				wl[bones["thigh_" + s[0]]] = wl.get(bones["thigh_" + s[0]], 0.0) + share * (1.0 - calf)
				wl[bones["calf_" + s[0]]] = wl.get(bones["calf_" + s[0]], 0.0) + share * calf
			var items := wl.keys()
			items.sort_custom(func(p, q): return wl[p] > wl[q])
			var total := 0.0
			for q in 4:
				total += wl[items[q]] if q < items.size() else 0.0
			for q in 4:
				if q < items.size():
					bs.append(items[q])
					ws.append(wl[items[q]] / total)
				else:
					bs.append(0)
					ws.append(0.0)
	var idx := PackedInt32Array()
	for j in DOWN:
		for i in AROUND:
			var a0 := j * (AROUND + 1) + i
			var b0 := a0 + AROUND + 1
			idx.append_array([a0, a0 + 1, b0, a0 + 1, b0 + 1, b0])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cs
	arr[Mesh.ARRAY_BONES] = bs
	arr[Mesh.ARRAY_WEIGHTS] = ws
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

static func _at(sk: Skeleton3D, bone: String) -> BoneAttachment3D:
	var at := BoneAttachment3D.new()
	at.bone_name = bone
	sk.add_child(at)
	return at

static func _part(parent: Node3D, mesh: Mesh, color: Color, pos: Vector3, rot := Vector3.ZERO, glow := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.6
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	mi.material_override = m
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## Osric's white collar (on the neck) and the gold cross on his chest
static func _collar(sk: Skeleton3D, look: Dictionary) -> void:
	var neck := _at(sk, "neck_01")
	var ring := TorusMesh.new()
	ring.inner_radius = 0.055
	ring.outer_radius = 0.072
	var rest := sk.get_bone_global_rest(sk.find_bone("neck_01"))
	# The ring lies level around the neck, in the bone's frame
	var c := _part(neck, ring, look.collar, Vector3.ZERO)
	c.transform = rest.affine_inverse() * Transform3D(Basis(), rest.origin + Vector3(0, 0.0, 0.005))
	var chest := _at(sk, "spine_03")
	var crest := sk.get_bone_global_rest(sk.find_bone("spine_03"))
	var cross := Node3D.new()
	chest.add_child(cross)
	cross.transform = crest.affine_inverse() * Transform3D(Basis(), Vector3(0, 1.3, 0.13))
	var bar := BoxMesh.new()
	bar.size = Vector3(0.016, 0.1, 0.01)
	_part(cross, bar, look.cross, Vector3.ZERO).material_override.metallic = 0.8
	var arm := BoxMesh.new()
	arm.size = Vector3(0.06, 0.016, 0.01)
	_part(cross, arm, look.cross, Vector3(0, 0.022, 0)).material_override.metallic = 0.8

## A bone's turn in the skeleton's frame at a moment of a clip (rest where it has no key)
static func _turn_at(sk: Skeleton3D, anim: Animation, bone: int, t: float) -> Basis:
	var b := Basis()
	while bone >= 0:
		var track := anim.find_track(NodePath("Armature/Skeleton3D:" + sk.get_bone_name(bone)), Animation.TYPE_ROTATION_3D)
		var q := anim.rotation_track_interpolate(track, t) if track >= 0 else sk.get_bone_rest(bone).basis.get_rotation_quaternion()
		b = Basis(q) * b
		bone = sk.get_bone_parent(bone)
	return b

## A pole in a hand, through the fist (where Aldric grips his sword). Whatever the hand
## does it stays upright, leaning forward by its meta "lean" (radians; a staff held out
## toward whoever is being healed): set again each time the skeleton is posed.
static func _pole(sk: Skeleton3D, length: float, below: float, wood: Color, side := "r") -> Node3D:
	var hand := _at(sk, "hand_" + side)
	var bone := sk.find_bone("hand_" + side)
	var grip := Vector3(-0.03 if side == "r" else 0.03, 0.085, 0.0)
	var pole := Node3D.new()
	pole.set_meta("lean", 0.0)
	hand.add_child(pole)
	var hold := func():
		var lean: float = pole.get_meta("lean")
		var turn := sk.get_bone_global_pose(bone).basis.orthonormalized()
		var up := (turn.inverse() * Vector3(0, cos(lean), sin(lean))).normalized()
		var across := up.cross(turn.inverse() * Vector3(0, 0, 1)).normalized()
		pole.transform = Transform3D(Basis(across, up, across.cross(up)), grip - up * below)
	sk.skeleton_updated.connect(hold)
	hold.call()
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.018
	shaft.bottom_radius = 0.02
	shaft.height = length
	_part(pole, shaft, wood, Vector3(0, length / 2.0, 0))
	return pole

static func _staff(sk: Skeleton3D, cfg: Dictionary) -> Node3D:
	# In the hand she casts with (the library's spell clips reach out with the left)
	var pole := _pole(sk, 1.75, 0.85, cfg.get("wood", Color("#6e5032")), "l")
	sk.get_parent().get_parent().set_meta("pole", pole)
	var orb := SphereMesh.new()
	orb.radius = 0.045
	orb.height = 0.09
	var glow: Color = cfg.get("orb", Color("#ffd98a"))
	var ball := _part(pole, orb, glow, Vector3(0, 1.79, 0), Vector3.ZERO, 3.0)
	var light := OmniLight3D.new()
	light.light_color = glow
	light.light_energy = 0.3
	light.omni_range = 1.2
	light.position = Vector3(0, 1.79, 0)
	pole.add_child(light)
	return ball

static func _spear(sk: Skeleton3D, cfg: Dictionary) -> void:
	var pole := _pole(sk, 2.0, 0.9, cfg.get("wood", Color("#6e5032")))
	# RiggedFigure3D levels it for a thrust (as it leans a staff toward the patient)
	sk.get_parent().get_parent().set_meta("pole", pole)
	var head := CylinderMesh.new()
	head.top_radius = 0.0
	head.bottom_radius = 0.03
	head.height = 0.22
	head.radial_segments = 4
	var tip := _part(pole, head, cfg.get("steel", Color("#b8bcc4")), Vector3(0, 2.1, 0))
	(tip.material_override as StandardMaterial3D).metallic = 0.8
	(tip.material_override as StandardMaterial3D).roughness = 0.35

## Aldric's longsword, held the way he holds it (RiggedFigure3D._hold), a little shorter
static func _sword(sk: Skeleton3D) -> void:
	var hand := _at(sk, "hand_r")
	var item: Node3D = (RiggedFigure3D.kept("res://assets/models/aldric/longsword.glb") as PackedScene).instantiate()
	var k := 0.92 / 1.2
	item.basis = Basis(Vector3(1, 0, 0), -PI / 2.0) * Basis.from_scale(Vector3.ONE * k)
	item.position = Vector3(-0.03, 0.085, 1.0 * k)
	hand.add_child(item)
	for mi in item.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if src:
				var m: StandardMaterial3D = src.duplicate()
				RiggedFigure3D.matte(m)
				mi.set_surface_override_material(i, m)

## A felt cap on the crown
static func _cap(sk: Skeleton3D, colour: Color) -> void:
	var head := _at(sk, "Head")
	var rest := sk.get_bone_global_rest(sk.find_bone("Head"))
	var cap := SphereMesh.new()
	cap.radius = 0.112
	cap.height = 0.17
	cap.is_hemisphere = true
	var crown := Node3D.new()
	head.add_child(crown)
	crown.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.RIGHT, -0.15), rest.origin + Vector3(0, 0.1, -0.005))
	var m := _part(crown, cap, colour, Vector3.ZERO)
	(m.material_override as StandardMaterial3D).roughness = 1.0

## A woodsman's axe, held by the haft, the head up
static func _axe(sk: Skeleton3D, cfg: Dictionary) -> void:
	var pole := _pole(sk, 0.8, 0.3, cfg.get("wood", Color("#5a3c26")))
	var blade := BoxMesh.new()
	blade.size = Vector3(0.02, 0.13, 0.15)
	var b := _part(pole, blade, cfg.get("steel", Color("#a7adb8")), Vector3(0, 0.72, 0.075))
	(b.material_override as StandardMaterial3D).metallic = 0.7
	(b.material_override as StandardMaterial3D).roughness = 0.45

## A spade, held by the shaft, the blade by the feet
static func _spade(sk: Skeleton3D) -> void:
	var pole := _pole(sk, 1.05, 0.78, Color("#6a4a2e"))
	var blade := BoxMesh.new()
	blade.size = Vector3(0.17, 0.24, 0.02)
	var b := _part(pole, blade, Color("#7a7468"), Vector3(0, 0.1, 0))
	(b.material_override as StandardMaterial3D).metallic = 0.5
	var grip := BoxMesh.new()
	grip.size = Vector3(0.13, 0.025, 0.025)
	_part(pole, grip, Color("#6a4a2e"), Vector3(0, 1.04, 0))

## A crossbow carried at the hip-high ready, the stock forward
static func _crossbow(sk: Skeleton3D) -> void:
	var pole := _pole(sk, 0.02, 0.0, Color("#5a3c26"))
	var stock := BoxMesh.new()
	stock.size = Vector3(0.05, 0.06, 0.55)
	_part(pole, stock, Color("#5a3c26"), Vector3(0, 0.03, 0.2))
	var stave := BoxMesh.new()
	stave.size = Vector3(0.5, 0.025, 0.04)
	var b := _part(pole, stave, Color("#3a2a20"), Vector3(0, 0.05, 0.4))
	(b.material_override as StandardMaterial3D).roughness = 0.8

## A boatman's hook on a long pole
static func _boathook(sk: Skeleton3D) -> void:
	var pole := _pole(sk, 2.0, 0.9, Color("#6e5032"))
	var iron := BoxMesh.new()
	iron.size = Vector3(0.025, 0.025, 0.2)
	var h := _part(pole, iron, Color("#6a6e76"), Vector3(0, 2.0, 0.08))
	(h.material_override as StandardMaterial3D).metallic = 0.7
	var barb := BoxMesh.new()
	barb.size = Vector3(0.025, 0.1, 0.025)
	_part(pole, barb, Color("#6a6e76"), Vector3(0, 2.04, 0.18)).material_override.metallic = 0.7

## A round loaf in the hand
static func _bread(sk: Skeleton3D) -> void:
	var hand := _at(sk, "hand_r")
	var loaf := SphereMesh.new()
	loaf.radius = 0.075
	loaf.height = 0.09
	_part(hand, loaf, Color("#b8803e"), Vector3(-0.04, 0.09, 0.05))

## A straw pallet and a blanket for someone lying down (posed in the lying clip's first
## frame: see RiggedFigure3D "lie"), in the model's space
static func _pallet(body: Node3D, lying: Dictionary) -> void:
	# He lies along +Z, head at -Z, his back on the ground: raised onto the pallet
	(body.find_child("Armature", true, false) as Node3D).position.y = 0.07
	var bed := BoxMesh.new()
	bed.size = Vector3(0.75, 0.07, 2.0)
	var p := _part(body, bed, lying.pallet, Vector3(0, 0.035, -0.1))
	(p.material_override as StandardMaterial3D).roughness = 1.0
	# A blanket from his chest to his feet
	var lump := CapsuleMesh.new()
	lump.radius = 0.34
	lump.height = 1.5
	var b := _part(body, lump, lying.blanket, Vector3(0, 0.15, 0.08), Vector3(PI / 2.0, 0, 0))
	b.scale = Vector3(1.0, 1.0, 0.56)
	(b.material_override as StandardMaterial3D).roughness = 1.0
