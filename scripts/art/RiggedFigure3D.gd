class_name RiggedFigure3D
extends Figure3D

## A clash fighter that is a skinned, animated model rather than Figure3D's code-built
## body: a sculpted suit bound to the Universal Animation Library's skeleton (see
## PlateRig and tools/bake_plate_rig.gd), playing that library's motion-captured clips
## (Quaternius, CC0; assets/models/ual). It keeps Figure3D's API (placement on the
## fight's line, play/loop/finish, flash and fade, chest and glow points), so the clash,
## heal and map scenes drive it the same way. Figure3D.make() picks it for any design
## with a "rig".
##
## A rig with a "kit" (Elara, Osric, Perrin) is put together from the Quaternius kits
## instead (KitFigure3D): the same skeleton, so the same clips and beats.
##
## Our beats (windup, strike, recover, hit, ...) are sections of the library's clips,
## re-timed to the clash's pacing: the attack winds up to just before its measured
## moment of impact, so the blow lands STRIKE_LAND after "strike" begins.

const UAL := "res://assets/models/ual/"
const HEIGHT := 1.78              # metres, helmet included (the skeleton stands 1.83)
const TURN := 0.45                # radians turned toward the camera from side-on
const WALK_STRIDE := 0.99         # metres a second the Walk clip's planted foot travels
const WALK_RATE := 3.6            # how fast that clip plays; the move's speed follows it

## Attack clips: [clip, end of the wind-up, impact, end of the follow-through] (seconds:
## where the sword hand is highest and furthest back, then furthest forward)
const ATTACKS := {"sword": ["Sword_Attack", 0.33, 0.45, 0.55],
	# The Risen rake with the right hand: drawn back high, then down across
	"claw": ["Zombie_Scratch", 0.5, 0.6, 0.85],
	# A spear is thrust, not swung: the cross-punch's drive, with the spear levelled (SPEAR_LEAN)
	"thrust": ["Punch_Cross", 0.3, 0.42, 0.6]}
const SPEAR_LEAN := {"windup": 0.5, "strike": 1.4, "recover": 0.0}   # radians forward of upright
const SHAMBLE_STRIDE := 0.87      # as WALK_STRIDE, for the Risen's Zombie_Walk_Fwd
const SHAMBLE_RATE := 2.6         # slower than the living walk
const CLIPS := {
	"UAL1_Standard": ["Sword_Idle", "Sword_Attack", "Jog_Fwd", "Walk", "Hit_Chest", "Death01",
		"Crouch_Idle", "Idle", "Punch_Cross", "Spell_Simple_Enter", "Spell_Simple_Shoot", "Spell_Simple_Exit",
		"Idle_Talking"],
	"UAL2_Standard": ["Sword_Block", "Hit_Knockback", "Zombie_Idle", "Zombie_Walk_Fwd",
		"Zombie_Scratch", "LayToIdle"],
}
const LOOPS := ["Sword_Idle", "Jog_Fwd", "Walk", "Crouch_Idle", "Idle", "Zombie_Idle", "Zombie_Walk_Fwd"]

## How far matte() tones the scanned materials down. The steel stays steel (its dark
## albedo needs the reflections to read as metal) but turns satin rather than mirror.
const MATTE_METAL := 0.7          # of the metal kept: the rest shows the plain steel colour
const MATTE_ROUGH := 0.4          # no part of it shinier than this (0 is a mirror)
const MATTE_SPECULAR := 0.3       # the shine of what isn't metal (0.5 is the default)
const MATTE_RELIEF := 0.6         # of the surface relief kept
const MATTE_TINT := Color(1.0, 1.0, 1.0)

static var _lib: AnimationLibrary
static var _lib_lock := Mutex.new()
## Models, meshes and skins once loaded, kept for the run: without a hold on them they
## drop out of the cache with the scene that used them, and every area and fight would
## read and import them again (about half a second for Aldric)
static var _kept := {}

var _rig: Dictionary
var _body: Node3D
var _ap: AnimationPlayer
var _clip_left := 0.0             # seconds left in the one-shot section playing
var _then_anim := ""
var _anim := ""
var _busy := false
var _size := HEIGHT / PlateRig.HEIGHT   # the model's scale: metres per skeleton unit
var _height := HEIGHT
var _orb: Node3D                  # a kit figure's staff orb
var _staff: Node3D                # and the staff, which leans out toward the patient as she heals
const STAFF_LEAN := 0.75          # radians from upright, at full stretch
var _shaded: Array[ShaderMaterial] = []   # a kit figure's recoloured cloth, skin and hair
var _moves := ""                  # "risen" (shamble and claw) or "lying" (on a sickbed); "" for the rest

func setup(c: Dictionary, facing: float) -> void:
	cfg = c
	dir = facing
	_side = 1.0 if facing > 0 else -1.0
	rotation.y = 0.0 if facing > 0 else PI
	style = BattleFigure.style_of(c)
	_rig = c.rig
	if _rig.has("kit"):
		_body = KitFigure3D.model(_rig.kit, c)
		add_child(_body)
		_size = float(KitFigure3D.looks()[_rig.kit].get("scale", 1.0))
		_height = KitFigure3D.height(_rig.kit)
		_orb = _body.get_meta("orb") if _body.has_meta("orb") else null
		_staff = _body.get_meta("pole") if _body.has_meta("pole") else null
		var look: Dictionary = KitFigure3D.looks()[_rig.kit]
		_moves = "lying" if look.has("lying") else look.get("moves", "")
		_own_kit(_body)
	else:
		_body = (kept(UAL + "UAL1_Standard.glb") as PackedScene).instantiate()
		add_child(_body)
		var sk: Skeleton3D = _body.find_child("Skeleton3D", true, false)
		sk.get_node("Mannequin").free()
		_body.find_child("AnimationPlayer", true, false).free()
		PlateRig.fit(sk)
		var suit := MeshInstance3D.new()
		suit.mesh = kept(_rig.mesh)
		suit.skin = kept(_rig.skin)
		sk.add_child(suit)
		suit.skeleton = suit.get_path_to(sk)
		_own(suit)
		if _rig.has("weapon"):
			_hold(sk)
	_body.scale = Vector3.ONE * _size
	_body.rotation.y = PI / 2.0 - TURN * _side
	_ap = AnimationPlayer.new()
	_body.add_child(_ap)
	_ap.root_node = NodePath("..")
	_ap.add_animation_library("", _library())
	_ap.playback_default_blend_time = 0.15
	loop("idle")
	if _moves != "lying":
		_ap.seek(randf() * 1.2, true)  # so two idle figures don't breathe in step

## A resource loaded once and held for the run (see _kept)
static func kept(path: String) -> Resource:
	if not _kept.has(path):
		_kept[path] = load(path)
	return _kept[path]

## Give every surface its own material, so flash and fade touch only this figure, toned
## (matte). No ink outline: pushed out along the scan's normals it shrouds the suit.
func _own(mi: MeshInstance3D) -> void:
	for i in mi.mesh.get_surface_count():
		var src := mi.mesh.surface_get_material(i) as StandardMaterial3D
		if src == null:
			continue
		var m: StandardMaterial3D = src.duplicate()
		matte(m)
		m.emission_enabled = true
		m.emission = Color.BLACK
		mi.set_surface_override_material(i, m)
		_mats.append(m)

## A kit figure's materials (all its own: KitFigure3D makes them per figure), taken in
## for flash and fade; the staff's light dims with it
func _own_kit(model: Node3D) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var found: Array = [mi.material_override]
		for i in mi.mesh.get_surface_count():
			found.append(mi.get_surface_override_material(i))
		for m in found:
			if m is ShaderMaterial and not _shaded.has(m):
				_shaded.append(m)
			elif m is StandardMaterial3D and not (_mats.has(m) or _glow_mats.has(m)):
				var sm := m as StandardMaterial3D
				if sm.emission_enabled:
					_glow_mats.append(sm)
				else:
					sm.emission_enabled = true
					sm.emission = Color.BLACK
					_mats.append(sm)
	for l in model.find_children("*", "OmniLight3D", true, false):
		l.set_meta("energy", l.light_energy)
		_lights.append(l)

func set_flash(v: float) -> void:
	super(v)
	for m in _shaded:
		m.set_shader_parameter("flash", Vector3(FLASH.r, FLASH.g, FLASH.b) * v)

func set_fade(a: float) -> void:
	super(a)
	for m in _shaded:
		m.set_shader_parameter("fade", a)

## Tone a sculpted, scanned material down to sit with the code-built figures and world:
## metal satin rather than mirror, its dents and engraving shallower.
## Shared with Gristle (HorseFigure2D), so the two match.
static func matte(m: StandardMaterial3D) -> void:
	m.metallic *= MATTE_METAL
	# The scanned roughness map stays: it holds the wear (bright scuffs, dull dents), and
	# without it the suit reflects only the dark ground and goes black
	if m.roughness_texture == null:
		m.roughness = maxf(m.roughness, MATTE_ROUGH)
	m.metallic_specular = MATTE_SPECULAR
	if m.normal_enabled:
		m.normal_scale *= MATTE_RELIEF
	var c := m.albedo_color
	m.albedo_color = Color(c.r * MATTE_TINT.r, c.g * MATTE_TINT.g, c.b * MATTE_TINT.b, c.a)

## The other figures' ink outline: not for the scanned suit (see _own)
func use_outline(_ink: Material) -> void:
	pass

## The sword in the right hand: its grip in the fist, blade out past the thumb
func _hold(sk: Skeleton3D) -> void:
	var slot := BoneAttachment3D.new()
	slot.bone_name = "hand_r"
	sk.add_child(slot)
	var w: Dictionary = _rig.weapon
	var item: Node3D = (kept(w.scene) as PackedScene).instantiate()
	var k: float = float(w.length) / float(w.size)
	item.basis = Basis(Vector3(1, 0, 0), -PI / 2.0) * Basis.from_scale(Vector3.ONE * k)
	item.position = Vector3(-0.03, 0.085, float(w.grip) * k)
	slot.add_child(item)
	for mi in item.find_children("*", "MeshInstance3D", true, false):
		_own(mi)

## The library's clips we use, in one library, idles and runs set to loop. Only the
## pelvis keeps its position track: every other bone keeps the fitted suit's lengths.
static func _library() -> AnimationLibrary:
	_lib_lock.lock()             # KitFigure3D.warm() may be loading it on a worker thread
	if _lib == null:
		_lib = AnimationLibrary.new()
	# Only what's missing, so a clip added to CLIPS arrives by live reload
	for f in CLIPS:
		var missing: Array = CLIPS[f].filter(func(c): return not _lib.has_animation(c))
		if not missing.is_empty():
			var scene: Node = (load(UAL + f + ".glb") as PackedScene).instantiate()
			var ap: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
			var src := ap.get_animation_library("")
			for name in missing:
				var a: Animation = src.get_animation(name).duplicate()
				for t in range(a.get_track_count() - 1, -1, -1):
					if a.track_get_type(t) == Animation.TYPE_POSITION_3D and not String(a.track_get_path(t)).ends_with(":pelvis"):
						a.remove_track(t)
				if name in LOOPS:
					a.loop_mode = Animation.LOOP_LINEAR
				_lib.add_animation(name, a)
			scene.free()
	_lib_lock.unlock()
	return _lib

# --- Animation (Figure3D's API) ----------------------------------------------

func loop(name: String) -> void:
	_anim = name
	_busy = false
	_clip_left = 0.0
	if _moves == "lying":
		# Held in the first frame of getting up: flat on his back
		_ap.play("LayToIdle", 0.0)
		_ap.seek(0.0, true)
		_ap.pause()
		return
	if _moves == "risen":
		match name:
			"run", "walk":
				_ap.play("Zombie_Walk_Fwd", 0.15, SHAMBLE_RATE)
			"hurt":
				_ap.play("Crouch_Idle", 0.25)
			_:
				_ap.play("Zombie_Idle", 0.2)
		return
	match name:
		"run":
			_ap.play("Jog_Fwd", 0.12, 1.1)
		"walk":
			_library()
			_ap.play("Walk", 0.15, WALK_RATE)
		"stand":
			_ap.play("Idle", 0.2)               # upright, out of battle
		"hurt":
			_ap.play("Crouch_Idle", 0.25)       # down on one knee, waiting for help
		_:
			_ap.play("Sword_Idle" if style not in ["cast", "thrust"] else "Idle", 0.2)

func play(name: String, then: String = "idle") -> void:
	_anim = name
	_then_anim = then
	var hit: Array = ATTACKS.claw if _moves == "risen" else (ATTACKS.thrust if style == "thrust" else ATTACKS.sword)
	var guard := "Zombie_Idle" if _moves == "risen" else ("Idle" if style == "thrust" else "Sword_Idle")
	match name:
		"windup":
			_section(hit[0], 0.0, hit[1], 0.34)
		"strike":
			_section(hit[0], hit[1], hit[3], (hit[3] - hit[1]) / 1.2, 0.02)
		"recover":
			# Ease straight back to guard. The rest of the attack clip lifts the blade up
			# through the target again, which reads as a second blow.
			if _moves == "risen":
				_section(hit[0], hit[3], 1.8, 0.55, 0.15)
			else:
				_section(guard, 0.0, 0.55, 0.55, 0.45)
		"hit":
			_section("Hit_Chest", 0.0, 0.33, 0.4)
		"dodge":
			_section("Sword_Block", 0.0, 0.3, 0.3)
		"fall":
			_section("Death01", 0.0, 1.3, 1.0)
		"raise":
			_section("Spell_Simple_Enter", 0.0, 0.53, 0.5)
		"bless":
			_section("Spell_Simple_Shoot", 0.0, 0.5, 0.4)
		"lower":
			_section("Spell_Simple_Exit", 0.0, 0.43, 0.35)
		"rise":
			_section(guard, 0.0, 0.4, 0.45, 0.35)
		_:
			_section(guard, 0.0, 0.2, 0.2)
	await anim_done

func finish() -> void:
	if _busy:
		await anim_done

## Play `clip` from `start` to `end`, sped up or slowed to take `secs`
func _section(clip: String, start: float, end: float, secs: float, blend := 0.1) -> void:
	var speed := clampf((end - start) / maxf(secs, 0.01), 0.3, 4.0)
	_ap.play_section(clip, start, end, blend, speed)
	_clip_left = (end - start) / speed
	_busy = true

func _process(delta: float) -> void:
	if _body:
		# Walking and standing face squarely ahead; anything else turns toward the camera
		var turn := 0.0 if _anim in ["walk", "stand"] or _moves == "lying" else TURN * _side
		_body.rotation.y = lerp_angle(_body.rotation.y, PI / 2.0 - turn, minf(1.0, delta * 10.0))
	if _staff:
		var lean := STAFF_LEAN if _anim in ["raise", "bless"] else float(SPEAR_LEAN.get(_anim, 0.0)) if style == "thrust" else 0.0
		_staff.set_meta("lean", lerpf(_staff.get_meta("lean"), lean, minf(1.0, delta * (22.0 if style == "thrust" else 8.0))))
	if not _busy:
		return
	_clip_left -= delta
	if _clip_left > 0.0:
		return
	_busy = false
	if _then_anim != "":
		loop(_then_anim)
	else:
		_ap.pause()                 # hold the last pose
	anim_done.emit()

## Seconds to walk a metre with the feet planted, for a figure drawn at `size`
func walk_seconds(size: float) -> float:
	if _moves == "risen":
		return 1.0 / (SHAMBLE_STRIDE * SHAMBLE_RATE * _size * size)
	return 1.0 / (WALK_STRIDE * WALK_RATE * _size * size)

func has_anim(name: String) -> bool:
	if name in ["raise", "bless", "lower"]:
		return style == "cast"
	return true

func current() -> String:
	return "" if (not _busy and _anim not in ["idle", "run", "walk", "stand", "hurt"]) else _anim

func chest() -> Vector3:
	return global_position + Vector3.UP * _height * 0.62

func glow_point() -> Vector3:
	if _orb:
		return _orb.global_position
	return chest() + Vector3.UP * 0.7
