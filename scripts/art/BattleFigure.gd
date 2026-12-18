class_name BattleFigure
extends RefCounted

## The big figures of the clash scene: each character drawn as a jointed body at about
## 100 art pixels tall (the map sprites are 34), seen from the side, facing right.
##
## A figure is a skeleton (pelvis, leaning torso, neck and head, two-part arms and legs,
## a weapon in the near hand) posed by joint angles, dressed from the same design as its
## map sprite (CharacterDesigns), and rendered frame by frame through CharacterArt, so it
## is lit, shaded and outlined like everything else.
##
## Angles, in degrees:
##   limbs  0 = hanging straight down, 90 = pointing forward, 180 = straight up
##   knees  how far the shin folds back from the thigh
##   elbows how far the forearm swings on, forward and up, from the upper arm
##   lean   the torso's tilt forward from upright;  tilt  the head's, on top of that
##   w      the weapon's direction on screen: 0 forward, -90 up, 90 down
## A pose also has x, y (shifts the pelvis; +y crouches) and wz (0: weapon behind the body).
##
## Animations (see anim()): idle, run, windup, strike, recover, hit, dodge, fall;
## hurt (a wounded stance) and rise; and for healers raise, bless, lower.
## An attack is windup then strike; the blow lands as strike's second frame shows.
##
## Views: the clash camera stands about 40 degrees round from side-on, so the party
## (near, view +1) is seen three-quarter from behind and enemies (far, view -1)
## three-quarter from the front. The body is still built side-on; _project() then turns
## it: forward lengths shorten, near and far limbs part, the torso shows its breadth,
## and what points toward the camera sits a little lower.
## Weapon styles: swing (sword, greatsword, axe, mace, spade, relic), thrust (spear),
## shoot (crossbow), claw (no weapon: the risen and the held), cast (staff).

const FS := Vector2i(200, 168)       # frame size, art pixels
const ANKLE := 4.0
const SHIN := 24.0
const THIGH := 24.0
const TORSO := 30.0
const NECK := 3.5
const UPPER_ARM := 17.0
const FOREARM := 15.5

## How far in front of its target a striker stops, in art pixels, by style
const REACH := {"swing": 74.0, "thrust": 96.0, "claw": 46.0, "shoot": 0.0, "cast": 60.0}

const BASE := {"x": 0.0, "y": 0.0, "lean": 4.0, "tilt": 0.0,
	"nh": 10.0, "nk": 4.0, "fh": -8.0, "fk": 4.0,
	"ns": 25.0, "ne": 55.0, "fs": -5.0, "fe": 25.0,
	"w": -60.0, "wz": 1.0, "draw": 0.0}

const YAW := 40.0                     # degrees the camera stands round from side-on
const PITCH := 16.0                   # and how far it looks down
const LAT_ARM := 7.0                  # how far the shoulders sit out from the spine
const LAT_LEG := 3.5
const BREADTH := 1.45                 # the torso's width, seen three-quarter

const STRIKE_LAND := 0.04
## The animations a clash uses; HEALED and HEALING are what a heal scene adds
const COMBAT := ["idle", "run", "windup", "strike", "recover", "hit", "dodge", "fall"]
const HEALED := ["hurt", "rise"]
const HEALING := ["idle", "raise", "bless", "lower"]             # time into "strike" when the blow lands

static var _cache: Dictionary = {}

# --- Animations ------------------------------------------------------------

static func style_of(cfg: Dictionary) -> String:
	match cfg.get("weapon", ""):
		"sword", "greatsword", "axe", "mace", "spade", "bread": return "swing"
		"spear": return "thrust"
		"crossbow": return "shoot"
		"staff": return "cast"
	if cfg.has("cross"):
		return "swing"
	return "claw"

## Key poses for a weapon style. Every style has stand, run1, run2, windup, strike, follow.
static func _keys(style: String) -> Dictionary:
	var k := {}
	match style:
		"swing":
			k.stand = {"nh": 16, "nk": 12, "fh": -14, "fk": 6, "y": 2, "lean": 6, "ns": 32, "ne": 62, "fs": 12, "fe": 40, "w": -55}
			k.windup = {"lean": -8, "y": 3, "nh": 18, "nk": 14, "fh": -20, "fk": 8, "ns": 168, "ne": 22, "fs": 30, "fe": 50, "w": -150, "wz": 0}
			k.strike = {"lean": 24, "x": 8, "y": 7, "nh": 50, "nk": 46, "fh": -34, "fk": 8, "ns": 102, "ne": -6, "fs": -30, "fe": 30, "w": 18}
			k.follow = {"lean": 28, "x": 9, "y": 8, "nh": 50, "nk": 48, "fh": -34, "fk": 8, "ns": 52, "ne": -12, "fs": -40, "fe": 20, "w": 78}
		"thrust":
			k.stand = {"nh": 16, "nk": 12, "fh": -14, "fk": 6, "y": 2, "lean": 6, "ns": 42, "ne": 48, "fs": 72, "fe": 18, "w": -28}
			k.windup = {"lean": -6, "x": -4, "y": 4, "nh": 14, "nk": 16, "fh": -22, "fk": 10, "ns": 28, "ne": 96, "fs": 62, "fe": 40, "w": -6}
			k.strike = {"lean": 22, "x": 10, "y": 7, "nh": 52, "nk": 46, "fh": -34, "fk": 6, "ns": 86, "ne": 4, "fs": 96, "fe": 0, "w": -2}
			k.follow = {"lean": 24, "x": 11, "y": 8, "nh": 52, "nk": 48, "fh": -34, "fk": 6, "ns": 88, "ne": 2, "fs": 98, "fe": 0, "w": 2}
		"shoot":
			k.stand = {"nh": 12, "nk": 8, "fh": -12, "fk": 6, "y": 1, "lean": 4, "ns": 80, "ne": 8, "fs": 70, "fe": 62, "w": -6}
			k.windup = {"lean": 2, "nh": 14, "nk": 10, "fh": -14, "fk": 6, "y": 2, "ns": 88, "ne": 0, "fs": 84, "fe": 72, "w": 0, "draw": 1}
			k.strike = {"lean": -6, "x": -3, "nh": 10, "nk": 8, "fh": -16, "fk": 8, "y": 2, "ns": 92, "ne": -2, "fs": 60, "fe": 40, "w": -8}
			k.follow = k.strike.duplicate()
		"claw":
			k.stand = {"nh": 14, "nk": 16, "fh": -12, "fk": 10, "y": 4, "lean": 16, "tilt": 8, "ns": 72, "ne": 18, "fs": 60, "fe": 28}
			k.windup = {"lean": -4, "y": 3, "nh": 16, "nk": 14, "fh": -16, "fk": 8, "ns": 150, "ne": 22, "fs": 132, "fe": 30, "tilt": -6}
			k.strike = {"lean": 30, "x": 10, "y": 8, "nh": 52, "nk": 48, "fh": -34, "fk": 8, "ns": 64, "ne": -18, "fs": 52, "fe": -8, "tilt": 10}
			k.follow = {"lean": 32, "x": 11, "y": 9, "nh": 52, "nk": 50, "fh": -34, "fk": 8, "ns": 30, "ne": -10, "fs": 22, "fe": 0, "tilt": 12}
		_: # cast: a staff held upright
			k.stand = {"nh": 12, "nk": 8, "fh": -10, "fk": 6, "y": 1, "lean": 3, "ns": 38, "ne": 44, "fs": 18, "fe": 54, "w": -84}
			k.windup = {"lean": -4, "ns": 150, "ne": 10, "fs": 40, "fe": 60, "w": -100}
			k.strike = {"lean": 18, "x": 6, "y": 5, "nh": 44, "nk": 40, "fh": -30, "fk": 8, "ns": 100, "ne": 0, "fs": -20, "fe": 30, "w": 10}
			k.follow = {"lean": 22, "x": 7, "y": 6, "nh": 44, "nk": 42, "fh": -30, "fk": 8, "ns": 60, "ne": -10, "fs": -30, "fe": 20, "w": 60}
	var st: Dictionary = k.stand
	k.stand2 = _with(st, {"y": st.get("y", 0) + 1.5, "ns": st.ns - 3, "fs": st.get("fs", 0) - 2})
	k.run1 = _with(st, {"lean": st.get("lean", 0) + 12, "nh": 40, "nk": 30, "fh": -24, "fk": 34, "y": 1})
	k.run2 = _with(st, {"lean": st.get("lean", 0) + 12, "nh": -20, "nk": 32, "fh": 34, "fk": 24, "y": -1})
	k.hit = _with(st, {"lean": -16, "x": -5, "tilt": -12, "ns": st.ns - 20, "ne": st.get("ne", 0) + 15,
		"fs": -30, "fe": 60, "nh": 4, "nk": 10, "fh": -24, "fk": 14, "y": 2})
	k.dodge = _with(st, {"lean": -24, "x": -6, "y": 9, "nh": 32, "nk": 62, "fh": -40, "fk": 42, "tilt": -6})
	# Wounded: bent over, a hand pressed to the chest
	k.hurt = _with(st, {"lean": 22, "tilt": 16, "y": 8, "x": -2, "nh": 30, "nk": 44, "fh": -4, "fk": 30,
		"fs": 40, "fe": 95, "ns": maxf(float(st.ns) - 20.0, 5.0), "ne": float(st.get("ne", 0)) + 10.0})
	k.hurt2 = _with(k.hurt, {"y": 9, "tilt": 18})
	k.kneel = _with(st, {"lean": 34, "y": 30, "x": -2, "nh": 90, "nk": 90, "fh": 34, "fk": 124,
		"ns": 8, "ne": 14, "fs": 2, "fe": 18, "tilt": 22, "w": 70})
	return k

static func _with(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := a.duplicate()
	out.merge(b, true)
	return out

static func _lerp_pose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for key in BASE:
		out[key] = lerpf(float(a.get(key, BASE[key])), float(b.get(key, BASE[key])), t)
	out.wz = b.get("wz", 1.0) if t >= 0.5 else a.get("wz", 1.0)
	return out

## Frame sequences: name -> [[pose, seconds], ...]
static func _sequences(style: String) -> Dictionary:
	var k := _keys(style)
	var seqs := {
		"idle": [[k.stand, 0.55], [k.stand2, 0.55]],
		"run": [[k.run1, 0.1], [k.run2, 0.1]],
		"windup": [[_lerp_pose(k.stand, k.windup, 0.5), 0.06], [k.windup, 0.2]],
		"strike": [[_lerp_pose(k.windup, k.strike, 0.55), STRIKE_LAND], [k.strike, 0.1], [k.follow, 0.2]],
		"recover": [[_lerp_pose(k.follow, k.stand, 0.5), 0.1], [k.stand, 0.05]],
		"hit": [[k.hit, 0.3]],
		"dodge": [[k.dodge, 0.3]],
		"fall": [[_lerp_pose(k.hit, k.kneel, 0.5), 0.14], [k.kneel, 0.6]],
		"hurt": [[k.hurt, 0.7], [k.hurt2, 0.7]],
		"rise": [[_lerp_pose(k.hurt, k.stand, 0.5), 0.14], [k.stand, 0.1]],
	}
	if style == "cast":
		# A healer lifts the staff overhead, then lowers it toward the one being healed
		var bless := {"lean": 10, "x": 3, "y": 2, "tilt": 8, "nh": 22, "nk": 18, "fh": -16, "fk": 6,
			"ns": 78, "ne": 8, "fs": 34, "fe": 74, "w": -22}
		# Held up and forward, so the arm doesn't cross the face
		var lift := _with(k.windup, {"lean": -2, "ns": 128, "ne": 22, "w": -96, "fs": 112, "fe": 34, "tilt": -8})
		seqs.raise = [[_lerp_pose(k.stand, lift, 0.5), 0.12], [lift, 0.3]]
		seqs.bless = [[_lerp_pose(lift, bless, 0.5), 0.08], [bless, 0.3]]
		seqs.lower = [[_lerp_pose(bless, k.stand, 0.5), 0.14], [k.stand, 0.1]]
	return seqs

## The frames of one animation for a figure: [{"tex": Texture2D, "time": float}, ...].
## `cfg` is a CharacterDesigns config (dressed in gear for party members).
## Frames are rendered once and kept.
## `view`: 0 side-on, +1 three-quarter from behind, -1 three-quarter from the front.
static func anim(cfg: Dictionary, name: String, view: int = 0) -> Array:
	var style := style_of(cfg)
	var key := "%d|%s|%d" % [hash(cfg), name, view]
	if _cache.has(key):
		return _cache[key]
	var out: Array = []
	for step in _sequences(style)[name]:
		var shapes := build(cfg, _with(BASE, step[0]), view)
		out.append({"tex": ImageTexture.create_from_image(CharacterArt.render(shapes, FS)), "time": step[1]})
	_cache[key] = out
	return out

## Render every animation a figure has, so a clash doesn't wait on it
static func prepare(cfg: Dictionary, view: int = 0, names: Array = COMBAT) -> void:
	var seqs := _sequences(style_of(cfg))
	for name in names:
		if seqs.has(name):
			anim(cfg, name, view)

## Where the glow of a held staff (or relic) is in the last frame of an animation, in
## art pixels from the feet, facing right; null if the figure carries none
static func glow_point(cfg: Dictionary, name: String, view: int = 0):
	var seq: Array = _sequences(style_of(cfg))[name]
	for sh in build(cfg, _with(BASE, seq[-1][0]), view):
		if sh.t == "h" and sh.r >= 7.0:
			return Vector2(sh.cx, sh.cy)
	return null

## Which way the clash camera sees a unit: the party from behind, enemies from the front
static func view_for(unit: Unit) -> int:
	return 1 if unit.is_player_controlled else -1

## Render animations of several figures ([cfg, view, names] lists) on worker threads,
## a frame per task, without holding up the game. Shapes are built here (the material
## ramps are cached in a shared static), only the pixel work is spread out.
static func prepare_async(figures: Array, host: Node) -> void:
	var jobs: Array = []       # {key, shapes, time}
	var counts: Dictionary = {}
	for fig in figures:
		var cfg: Dictionary = fig[0]
		var view: int = fig[1]
		var seqs := _sequences(style_of(cfg))
		var names: Array = fig[2] if fig.size() > 2 else COMBAT
		for name in names:
			if not seqs.has(name):
				continue
			var key := "%d|%s|%d" % [hash(cfg), name, view]
			if _cache.has(key) or counts.has(key):
				continue
			counts[key] = seqs[name].size()
			for step in seqs[name]:
				jobs.append({"key": key, "shapes": build(cfg, _with(BASE, step[0]), view), "time": step[1]})
	if jobs.is_empty():
		return
	var images: Array = []
	images.resize(jobs.size())
	var lock := Mutex.new()
	var work := func(i: int) -> void:
		var img := CharacterArt.render(jobs[i].shapes, FS)
		lock.lock()
		images[i] = img
		lock.unlock()
	var task := WorkerThreadPool.add_group_task(work, jobs.size())
	while not WorkerThreadPool.is_group_task_completed(task):
		await host.get_tree().process_frame
	WorkerThreadPool.wait_for_group_task_completion(task)
	var frames: Dictionary = {}
	for i in jobs.size():
		var key: String = jobs[i].key
		if not frames.has(key):
			frames[key] = []
		frames[key].append({"tex": ImageTexture.create_from_image(images[i]), "time": jobs[i].time})
	for key in frames:
		if not _cache.has(key):
			_cache[key] = frames[key]

static var _risen_count := 0

## The design a unit is drawn from: party members wear their gear
static func config_for(unit: Unit) -> Dictionary:
	var kind := unit.sprite_kind
	if unit.is_player_controlled and unit.has_meta("entry"):
		var id: String = unit.get_meta("entry").get("unit", "")
		if GameState.is_party_unit(id):
			return CharacterDesigns.dressed_config(kind, GameState.gear_look(GameState.equipped(id)))
	var cfg := CharacterDesigns._config(kind)
	if kind == "risen":
		# Every other one a woman, kept with the unit so it's the same one in every scene
		if not unit.has_meta("kit"):
			unit.set_meta("kit", "risen_f" if _risen_count % 2 == 1 else "risen")
			_risen_count += 1
		cfg.rig = {"kit": unit.get_meta("kit")}
	elif kind == "held":
		# Men and women by turns, as the Risen are
		if not unit.has_meta("kit"):
			unit.set_meta("kit", "held_f" if _risen_count % 2 == 1 else "held")
			_risen_count += 1
		cfg.rig = {"kit": unit.get_meta("kit")}
	return cfg

# --- The body --------------------------------------------------------------

## Direction of a limb at `deg` (0 down, 90 forward)
static func _limb(deg: float) -> Vector2:
	var r := deg_to_rad(deg)
	return Vector2(sin(r), cos(r))

## Where a figure's joints are in pose `p`, side-on, facing right, in art pixels from
## the feet (y down). build() dresses these; Figure3D lifts them into 3D.
##   hip, shoulder, head (centre); up, across (the spine's up and forward), head_up;
##   legs.n/.f: hip, knee, ankle;  arms.n/.f: root, elbow, hand;  s: size
static func joints(cfg: Dictionary, p: Dictionary) -> Dictionary:
	var s: float = 1.06 if cfg.get("tall", false) else 1.0
	var hunch: float = 12.0 if cfg.get("hunch", false) else 0.0
	var hip := Vector2(p.x, -(ANKLE + SHIN + THIGH) * s + p.y)
	var lean := deg_to_rad(p.lean + hunch)
	var up := Vector2(sin(lean), -cos(lean))
	var across := Vector2(cos(lean), sin(lean))     # forward, square to the spine
	var shoulder := hip + up * TORSO * s
	var tilt := lean + deg_to_rad(p.tilt + hunch * 0.5)
	var head_up := Vector2(sin(tilt), -cos(tilt))
	var head := shoulder + up * NECK + head_up * 8.5

	var legs := {}
	for side in ["n", "f"]:
		var h: float = p[side + "h"]
		var knee := hip + _limb(h) * THIGH * s
		var ankle := knee + _limb(h - p[side + "k"]) * SHIN * s
		legs[side] = {"hip": hip + Vector2(1.5 if side == "n" else -1.5, 0), "knee": knee, "ankle": ankle}
	var arms := {}
	for side in ["n", "f"]:
		var sa: float = p[side + "s"]
		var root := shoulder + across * (1.0 if side == "n" else -1.5) + up * -2.0
		var elbow := root + _limb(sa) * UPPER_ARM * s
		var hand := elbow + _limb(sa + p[side + "e"]) * FOREARM * s
		arms[side] = {"root": root, "elbow": elbow, "hand": hand}
	return {"s": s, "hip": hip, "up": up, "across": across, "shoulder": shoulder,
		"head_up": head_up, "head": head, "legs": legs, "arms": arms}

static func build(cfg: Dictionary, p: Dictionary, view: int = 0) -> Array:
	var A := CharacterArt
	var out: Array = []
	var wide: float = 0.86 if cfg.get("thin", false) else 1.0
	var j := joints(cfg, p)

	var skin := A.mat(cfg.get("skin", Color("#d9a27e")), "skin")
	var hands := A.mat(cfg.get("hands", cfg.get("skin", Color("#d9a27e"))), "skin" if cfg.get("hands") == cfg.get("skin") else "leather")
	var top := A.mat(cfg.get("top", Color("#6a6a6a")), cfg.get("top_kind", "cloth"))
	var sleeve := A.mat(cfg.get("sleeve", cfg.get("top", Color("#6a6a6a"))), cfg.get("sleeve_kind", "cloth"))
	var hose := A.mat(cfg.get("hose", Color("#4a4236")), cfg.get("hose_kind", "cloth"))
	var boots := A.mat(cfg.get("boots", Color("#3a2a1c")), "leather")
	var top_o := {"pattern": cfg.get("top_pattern", "")}
	var sleeve_o := {"pattern": cfg.get("sleeve_pattern", "")}

	# Skeleton
	var hip: Vector2 = j.hip
	var up: Vector2 = j.up
	var across: Vector2 = j.across
	var shoulder: Vector2 = j.shoulder
	var head_up: Vector2 = j.head_up
	var head: Vector2 = j.head
	var legs: Dictionary = j.legs
	var arms: Dictionary = j.arms

	# Far limbs, a shade darker, behind everything
	var mark := out.size()
	_arm(out, arms.f, sleeve, hands, sleeve_o, 1.0, -1, wide, cfg)
	mark = _tag(out, mark, {"lat": -LAT_ARM})
	_leg(out, legs.f, hose, boots, 2.0, -1, wide)
	mark = _tag(out, mark, {"lat": -LAT_LEG})
	_leg(out, legs.n, hose, boots, 4.0, 0, wide)
	mark = _tag(out, mark, {"lat": LAT_LEG})

	# Long hair falls behind the back
	if cfg.get("hair", "") == "long" and not ["hood", "coif", "wimple"].has(cfg.get("head", "")):
		var hair := A.mat(cfg.get("hair_c", Color("#5e3e28")), "hair")
		out.append(A.line(head - across * 4.0, shoulder - across * 6.0 - up * 10.0, 8.0, hair, 5.5))
		if cfg.has("hair_streak"):
			out.append(A.line(head - across * 5.5 + up * 2.0, shoulder - across * 7.0 - up * 6.0, 1.6, A.mat(cfg.hair_streak, "hair"), 5.6))

	mark = out.size()
	# Torso, with its garments
	var chest := shoulder - up * 8.0 + across * 1.5
	var waist := hip + up * 8.0
	out.append(A.ellipse(hip.x, hip.y, 8.5 * wide, 6.5, top, 5.9, top_o))
	out.append(A.line(waist, chest, 13.5 * wide, top, 6.0, top_o))
	out.append(A.ellipse(chest.x, chest.y, 9.0 * wide, 10.0, top, 6.1, top_o))
	var thighs: Vector2 = (legs.n.knee + legs.f.knee) / 2.0
	if cfg.has("skirt"):
		# A long garment to the ankles: robes, gowns, shrouds
		var ankles: Vector2 = (legs.n.ankle + legs.f.ankle) / 2.0
		var hem: Vector2 = ankles + Vector2(0, -3)
		var robe := A.mat(cfg.skirt)
		var ro := {"ragged": int(cfg.get("skirt_ragged", 0))} if cfg.get("skirt_ragged", 0) else {}
		out.append(A.line(hip, hem, 18.0 * wide, robe, 7.0, ro))
		out.append(A.line(hip + across * 2.0, legs.n.ankle + Vector2(5, -3), 12.0 * wide, robe, 7.05, ro))
		out.append(A.line(hip - across * 2.0, legs.f.ankle + Vector2(-5, -3), 12.0 * wide, robe, 6.95, ro.merged({"tone": -1})))
	if cfg.has("over"):
		var over := A.mat(cfg.over)
		var oo := {"ragged": int(cfg.get("over_ragged", 0))} if cfg.get("over_ragged", 0) else {}
		var hem := hip.lerp(thighs, 0.8)
		out.append(A.line(shoulder - up * 2.0, hip + up * 4.0, 17.0 * wide, over, 7.2, oo))
		out.append(A.ellipse(chest.x, chest.y, 9.6 * wide, 10.4, over, 7.21, oo))
		out.append(A.line(hip + up * 4.0, hem, 15.0 * wide, over, 7.22, oo))
		out.append(A.line(hip + up * 4.0 + across * 3.0, hem + across * 6.0, 9.0 * wide, over, 7.23, oo))
		out.append(A.line(hip + up * 4.0 - across * 3.0, hem - across * 6.0, 9.0 * wide, over, 7.19, oo.merged({"tone": -1})))
		if cfg.has("over_trim"):
			out.append(A.line(shoulder - up * 2.0, shoulder - up * 2.0 + across * 3.5, 3.0, A.mat(cfg.over_trim, "metal"), 7.3))
	mark = _tag(out, mark, {"widen": BREADTH})
	if cfg.has("apron"):
		var apron := A.mat(cfg.apron, cfg.get("apron_kind", "cloth"))
		out.append(A.line(hip + up * 10.0 + across * 5.0, hip.lerp(thighs, 0.9) + across * 6.0, 7.0, apron, 7.4))
	if cfg.has("sash"):
		out.append(A.line(hip + up * 4.0 - across * 7.0, hip + up * 4.0 + across * 7.0, 3.0, A.mat(cfg.sash), 7.5))
	if cfg.has("belt"):
		out.append(A.line(hip + up * 3.0 - across * 7.5 * wide, hip + up * 3.0 + across * 7.5 * wide, 3.0, A.mat(cfg.belt, "leather"), 7.6))
		if cfg.has("buckle"):
			var b := hip + up * 3.0 + across * 6.5 * wide
			out.append(A.ellipse(b.x, b.y, 1.6, 1.6, A.mat(cfg.buckle, "metal"), 7.7))
	if cfg.has("collar"):
		out.append(A.line(shoulder - up * 1.0 - across * 2.0, shoulder - up * 1.0 + across * 4.0, 3.0, A.mat(cfg.collar), 7.8))
	# Bands round the body reach across its breadth
	mark = _tag(out, mark, {"span": BREADTH, "lat": 1.0})

	_head(out, cfg, head, head_up, skin, view)
	mark = out.size()

	# The weapon, then the near arm over it (unless it's swung back behind the body)
	var w_dir := Vector2(cos(deg_to_rad(p.w)), sin(deg_to_rad(p.w)))
	_weapon(out, cfg, arms.n.hand, w_dir, arms.f.hand, p, 13.0 if p.wz >= 0.5 else 0.5)
	_arm(out, arms.n, sleeve, hands, sleeve_o, 12.0, 0, wide, cfg)
	_tag(out, mark, {"lat": LAT_ARM})
	if view != 0:
		_project(out, view)
	return out

## Give the shapes from `from` on these keys (unless they have their own); returns the end
static func _tag(out: Array, from: int, keys: Dictionary) -> int:
	for i in range(from, out.size()):
		for k in keys:
			if not out[i].has(k):
				out[i][k] = keys[k]
	return out.size()

## Turn a side-on figure to the clash camera (see the notes at the top). Each shape's
## "lat" is how far it sits toward the camera (+) or away (-) from the spine;
## "widen" broadens a body part, "span" stretches a band across it.
static func _project(out: Array, view: int) -> void:
	var c := cos(deg_to_rad(YAW))
	var sn := sin(deg_to_rad(YAW))
	var dip := sin(deg_to_rad(PITCH))
	var to_screen := func(v: Vector2, lat: float) -> Vector2:
		return Vector2(v.x * c + lat * sn * view, v.y + (lat * c - view * v.x * sn) * dip)
	for sh in out:
		var lat: float = sh.get("lat", 0.0)
		var widen: float = sh.get("widen", 1.0)
		match sh.t:
			"e":
				var was := Vector2(sh.cx, sh.cy)
				var now: Vector2 = to_screen.call(was, lat)
				sh.cx = now.x
				sh.cy = now.y
				sh.rx *= widen
				if sh.has("clip"):
					var d := now - was
					sh.clip = [sh.clip[0] + d.x, sh.clip[1] + d.y, sh.clip[2] + d.x, sh.clip[3] + d.y]
				sh.bb = Rect2(sh.cx - sh.rx, sh.cy - sh.ry, sh.rx * 2, sh.ry * 2)
			"l":
				var a: Vector2 = to_screen.call(sh.a, lat)
				var b: Vector2 = to_screen.call(sh.b, lat)
				if sh.has("span"):
					var mid := (a + b) / 2.0
					a = mid + (a - mid) * Vector2(sh.span / c, 1.0)
					b = mid + (b - mid) * Vector2(sh.span / c, 1.0)
				sh.a = a
				sh.b = b
				sh.w *= widen
				sh.bb = Rect2(a, Vector2.ZERO).expand(b).grow(sh.w / 2.0)
			"x":
				var q: Vector2 = to_screen.call(Vector2(sh.x + 0.5, sh.y + 0.5), lat)
				sh.x = int(floor(q.x))
				sh.y = int(floor(q.y))
				sh.bb = Rect2(sh.x, sh.y, 1, 1)
			"h":
				var q: Vector2 = to_screen.call(Vector2(sh.cx, sh.cy), lat)
				sh.cx = q.x
				sh.cy = q.y
				sh.bb = Rect2(q.x - sh.r, q.y - sh.r, sh.r * 2, sh.r * 2)

static func _arm(out: Array, a: Dictionary, sleeve: Dictionary, hands: Dictionary, o: Dictionary, z: float, tone: int, wide: float, cfg: Dictionary) -> void:
	var A := CharacterArt
	var to := o.merged({"tone": tone})
	out.append(A.ellipse(a.root.x, a.root.y + 1.0, 5.2 * wide, 5.2 * wide, sleeve, z - 0.01, to))
	out.append(A.line(a.root, a.elbow, 8.2 * wide, sleeve, z, to))
	out.append(A.line(a.elbow, a.hand, 7.0 * wide, sleeve, z + 0.05, to))
	out.append(A.ellipse(a.hand.x, a.hand.y, 3.4, 3.4, hands, z + 0.1, {"tone": tone}))
	if cfg.get("reach", false) or cfg.get("hunch", false):
		# Clawed fingers on the dead
		var d: Vector2 = (a.hand - a.elbow).normalized()
		for i in 3:
			var f: Vector2 = a.hand + d.rotated((i - 1) * 0.45) * 4.5
			out.append(A.line(a.hand, f, 1.4, hands, z + 0.12, {"tone": tone}))

static func _leg(out: Array, l: Dictionary, hose: Dictionary, boots: Dictionary, z: float, tone: int, wide: float) -> void:
	var A := CharacterArt
	out.append(A.line(l.hip, l.knee, 10.5 * wide, hose, z, {"tone": tone}))
	out.append(A.line(l.knee, l.ankle, 8.2 * wide, hose, z + 0.05, {"tone": tone}))
	# Boots to mid-shin, and a foot pointing forward
	out.append(A.line(l.knee.lerp(l.ankle, 0.45), l.ankle, 9.0 * wide, boots, z + 0.1, {"tone": tone}))
	out.append(A.line(l.ankle + Vector2(-2.5, 0.5), l.ankle + Vector2(7.0, 1.5), 5.6, boots, z + 0.12, {"tone": tone}))

static func _head(out: Array, cfg: Dictionary, c: Vector2, up: Vector2, skin: Dictionary, view: int = 0) -> void:
	var A := CharacterArt
	var fwd := Vector2(-up.y, up.x)      # facing direction, square to the head's up
	var at := func(f: float, u: float) -> Vector2: return c + fwd * f + up * u
	var head_kind: String = cfg.get("head", "")
	var covered := ["hood", "coif", "wimple"].has(head_kind)

	if covered:
		var hm := A.mat(cfg.get(head_kind, Color("#5c3a24")), "metal" if head_kind == "coif" else "cloth")
		var ho := {"pattern": "mail"} if head_kind == "coif" else {}
		var back: Vector2 = at.call(-1.5, 0.5)
		out.append(A.ellipse(back.x, back.y, 9.0, 9.5, hm, 8.8, ho))
		var drape: Vector2 = at.call(-3.0, -8.0)
		out.append(A.ellipse(drape.x, drape.y, 7.5, 4.0, hm, 8.7, ho))
		# From behind only the edge of the cheek shows
		var face: Vector2 = at.call(3.4, -0.8) if view > 0 else at.call(2.2, -0.6)
		out.append(A.ellipse(face.x, face.y, 2.2 if view > 0 else 5.6, 5.6 if view > 0 else 6.4, skin, 9.0, {"lat": 4.0 if view > 0 else 0.0}))
	else:
		out.append(A.ellipse(c.x, c.y, 7.2, 8.0, skin, 8.9))
		var ear: Vector2 = at.call(-1.5, 0.0)
		out.append(A.ellipse(ear.x, ear.y, 1.6, 2.2, skin, 9.05, {"tone": -1, "lat": 6.0}))
	# Nose and chin
	var nose: Vector2 = at.call(6.8, -0.2)
	if view <= 0:
		out.append(A.ellipse(nose.x, nose.y, 1.8, 1.6, skin, 9.1))

	# Hair, caps
	var hair_kind: String = cfg.get("hair", "")
	if not covered and hair_kind != "":
		var hm := A.mat(cfg.get("hair_c", Color("#4a3226")), "hair")
		match hair_kind:
			"tonsure":
				var ring: Vector2 = at.call(-2.5, 1.5)
				out.append(A.ellipse(ring.x, ring.y, 6.5, 5.0, hm, 9.2, {"clip": [c.x - 12, c.y - 3, c.x + 12, c.y + 6]}))
			_:
				# From behind, the hair covers most of the head
				var cap: Vector2 = at.call(-1.0, 2.0) if view > 0 else at.call(-2.0, 3.0)
				out.append(A.ellipse(cap.x, cap.y, 7.8 if view > 0 else 7.4, 7.4 if view > 0 else 6.2, hm, 9.2, {"lat": 2.0 if view > 0 else 0.0}))
				var fringe: Vector2 = at.call(3.0, 5.6)
				out.append(A.ellipse(fringe.x, fringe.y, 4.2, 2.2, hm, 9.25))
				if hair_kind == "messy":
					for i in 3:
						var tuft: Vector2 = at.call(-6.0 + i * 3.5, 8.0)
						out.append(A.ellipse(tuft.x, tuft.y, 1.8, 1.6, hm, 9.26))
	if head_kind == "cap":
		var cm := A.mat(cfg.get("cap", Color("#5a4a36")))
		var cap2: Vector2 = at.call(-1.0, 5.0)
		out.append(A.ellipse(cap2.x, cap2.y, 8.0, 4.4, cm, 9.3))

	# Beard, stubble, scar
	if cfg.has("beard"):
		var bm := A.mat(cfg.beard, "hair")
		var chin: Vector2 = at.call(3.8, -5.5)
		out.append(A.ellipse(chin.x, chin.y, 4.6, 3.8, bm, 9.35))
		var jaw: Vector2 = at.call(0.5, -3.5)
		out.append(A.ellipse(jaw.x, jaw.y, 3.0, 3.0, bm, 9.34, {"lat": 3.0}))
	elif cfg.get("stubble", false):
		var sc: Color = cfg.get("skin", Color.WHITE).darkened(0.25)
		for q in [Vector2(3, -5), Vector2(5, -4.5), Vector2(1.5, -4), Vector2(4, -6)]:
			var pt: Vector2 = at.call(q.x, q.y)
			out.append(A.px(int(floor(pt.x)), int(floor(pt.y)), sc, 9.4))

	# Eyes and brows (exact pixels): one side-on, both from the front, none from behind
	var eye_c: Color = cfg.get("eye", Color("#2a1d1a"))
	var brow_c: Color = cfg.get("brow", Color("#4a3226"))
	var sides: Array = [] if view > 0 else ([2.5, -2.5] if view < 0 else [0.0])
	for lat in sides:
		var eye: Vector2 = at.call(4.4, 1.2)
		var o := {"lat": lat}
		if cfg.get("sockets", false):
			out.append(A.ellipse(eye.x, eye.y, 1.8, 1.6, A.mat(Color("#2a2a26")), 9.45, o))
		out.append(A.px(int(floor(eye.x)), int(floor(eye.y)), eye_c, 9.5).merged(o))
		out.append(A.px(int(floor(eye.x)), int(floor(eye.y)) - 1, eye_c.darkened(0.2), 9.5).merged(o))
		var brow: Vector2 = at.call(4.4, 3.4)
		out.append(A.px(int(floor(brow.x)), int(floor(brow.y)), brow_c, 9.5).merged(o))
		out.append(A.px(int(floor(brow.x)) - 1, int(floor(brow.y)), brow_c, 9.5).merged(o))
		if cfg.get("glow_eyes", false) or cfg.get("candle_eyes", false):
			out.append(A.halo(eye.x, eye.y, 4.0, eye_c, 0.6).merged(o))
	if cfg.get("scar", false):
		var s0: Vector2 = at.call(2.0, 2.5)
		var s1: Vector2 = at.call(3.5, -2.0)
		out.append(A.line(s0, s1, 1.0, A.mat(Color("#b06a58"), "skin"), 9.42))

# --- Weapons ---------------------------------------------------------------

static func _weapon(out: Array, cfg: Dictionary, hand: Vector2, d: Vector2, off_hand: Vector2, p: Dictionary, z: float) -> void:
	var A := CharacterArt
	var n := Vector2(-d.y, d.x)       # square to the weapon
	var steel := A.mat(cfg.get("steel", Color("#a7adb8")), "metal")
	var hilt := A.mat(cfg.get("hilt", Color("#4a3a2a")), "leather")
	var wood := A.mat(cfg.get("wood", Color("#6b4a2e")), "wood")
	var gold := A.mat(Color("#c9a659"), "metal")
	var kind: String = cfg.get("weapon", "")
	if kind == "" and cfg.has("cross"):
		kind = "relic"
	match kind:
		"sword", "greatsword":
			var big := kind == "greatsword"
			var blade := 44.0 if big else 34.0
			out.append(A.line(hand - d * (7.0 if big else 4.5), hand + d * 3.0, 2.6, hilt, z))
			out.append(A.ellipse((hand - d * (8.0 if big else 5.5)).x, (hand - d * (8.0 if big else 5.5)).y, 2.0, 2.0, gold, z + 0.01))
			out.append(A.line(hand + d * 3.0 - n * 5.5, hand + d * 3.0 + n * 5.5, 2.6, gold, z + 0.02))
			out.append(A.line(hand + d * 4.0, hand + d * blade, 4.4 if big else 3.6, steel, z + 0.03))
			out.append(A.line(hand + d * blade, hand + d * (blade + 4.0), 1.8, steel, z + 0.03))
		"axe":
			out.append(A.line(hand - d * 8.0, hand + d * 30.0, 3.2, wood, z))
			var head := hand + d * 26.0 - n * 4.0
			out.append(A.ellipse(head.x, head.y, 5.0, 5.0, steel, z + 0.02))
			out.append(A.line(hand + d * 22.0 - n * 7.5, hand + d * 30.0 - n * 7.5, 3.0, steel, z + 0.03))
		"mace":
			out.append(A.line(hand - d * 6.0, hand + d * 24.0, 3.0, wood, z))
			var ball := hand + d * 27.0
			out.append(A.ellipse(ball.x, ball.y, 5.0, 5.0, steel, z + 0.02))
		"spade":
			out.append(A.line(hand - d * 10.0, hand + d * 30.0, 3.0, wood, z))
			out.append(A.line(hand + d * 30.0, hand + d * 39.0, 7.0, steel, z + 0.02))
		"bread":
			out.append(A.ellipse(hand.x, hand.y, 4.5, 3.5, A.mat(Color("#c08a4a")), z))
		"spear":
			out.append(A.line(hand - d * 24.0, hand + d * 46.0, 3.0, wood, z))
			out.append(A.line(hand + d * 46.0, hand + d * 52.0, 4.6, steel, z + 0.02))
			out.append(A.line(hand + d * 52.0, hand + d * 57.0, 2.0, steel, z + 0.02))
		"staff":
			out.append(A.line(hand - d * 28.0, hand + d * 34.0, 3.2, wood, z))
			var orb_c: Color = cfg.get("orb", Color("#ffd27a"))
			var orb := hand + d * 37.0
			out.append(A.ellipse(orb.x, orb.y, 3.6, 3.6, A.mat(orb_c, "glow"), z + 0.02))
			out.append(A.halo(orb.x, orb.y, 9.0, orb_c, 0.5))
		"crossbow":
			out.append(A.line(hand - d * 8.0, hand + d * 20.0, 4.0, wood, z))
			var tip := hand + d * 17.0
			out.append(A.line(tip - n * 13.0, tip + d * 1.5, 2.4, wood, z + 0.02))
			out.append(A.line(tip + n * 13.0, tip + d * 1.5, 2.4, wood, z + 0.02))
			var nock: Vector2 = hand + d * (14.0 - 10.0 * p.draw)
			var string := A.mat(Color("#e8e2c8"))
			out.append(A.line(tip - n * 13.0, nock, 1.0, string, z + 0.03))
			out.append(A.line(tip + n * 13.0, nock, 1.0, string, z + 0.03))
			if p.draw > 0.5:
				out.append(A.line(nock, hand + d * 24.0, 1.6, A.mat(Color("#6b4a2e"), "wood"), z + 0.04))
		"relic":
			var cm := A.mat(cfg.get("cross", Color("#b8923e")), "metal")
			out.append(A.line(hand - d * 3.0, hand + d * 16.0, 2.6, cm, z))
			out.append(A.line(hand + d * 11.0 - n * 4.0, hand + d * 11.0 + n * 4.0, 2.4, cm, z + 0.01))
			out.append(A.halo((hand + d * 12.0).x, (hand + d * 12.0).y, 7.0, Color("#ff6a3a"), 0.35))
