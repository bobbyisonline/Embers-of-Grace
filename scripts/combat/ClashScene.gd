extends CanvasLayer
class_name ClashScene

## The close-up of a fight. The map zooms in on the two units, cuts to a side-on view
## of them facing each other across a landscape painted from the ground they fight on,
## plays the exchange blow by blow, and cuts back. The exchange is rolled before this
## starts (CombatMath.resolve); this only shows it.
##
##   the camera stands about 40 degrees round from side-on: the party near, lower
##   left, seen from behind; the enemy further off, upper right, seen from the front
##   a plate for each: the enemy's top left, the party's bottom right
##
## The fighters are BattleFigure's jointed figures, about 100 art pixels tall, played
## through real animations: run in, wind up, strike, recover, run back; flinch, dodge,
## kneel and fall. Figures and landscape are pixel art at PX screen pixels per art pixel.
## Press Enter, Space, Esc or click to speed it up.

const PX := 3
const ART := Vector2i(428, 240)      # backdrop size in art pixels
const HORIZON := 80                  # art row where sky meets ground
## The line the fight runs along, from the party's mark (near) to the enemy's (far),
## in screen pixels; how long it is in the world, in near-size pixels; and how big a
## figure is at the far end. Ranged fights stand further apart.
## Ranged marks lie on the same line, further out, so the road runs under both.
const NEAR := {false: Vector2(400, 618), true: Vector2(328, 640)}
const FAR := {false: Vector2(880, 470), true: Vector2(952, 448)}
const LENGTH := {false: 560.0, true: 720.0}
const FAR_SCALE := 0.68
const PLATE_H := 132
const SKIP_SPEED := 4.0
const STANDOFF := 40.0               # screen px kept between a weapon's reach and its target

const SKY_DAY := [Color("#5f7fa0"), Color("#d6c69c")]
const SKY_NIGHT := [Color("#06080f"), Color("#232b4c")]
const GROUND := {"grass": Color("#5f7d3d"), "forest": Color("#46652f"), "road": Color("#8a724f")}

var _world: Node2D
var _fighters: Dictionary = {}       # "atk"/"def" -> Fighter
var _plates: Dictionary = {}         # "atk"/"def" -> Plate
var _units: Dictionary = {}
var _dim: ColorRect
var _flash: ColorRect
var _fade: ColorRect
var _hint: Label
var _ranged: bool = false
var _night_tint: Color = Color.WHITE

static var _flash_shader: Shader
static var _backdrops: Dictionary = {}

## Zoom the map in on the fight, show it close up, and come back.
## `camera` is the battle map's camera; `terrain` the TerrainType the defender stands on.
static func play(host: Node, camera: Camera2D, attacker: Unit, defender: Unit, f: Dictionary,
		events: Array, terrain: int, night_tint = null) -> void:
	var c := ClashScene.new()
	c.layer = 50
	host.add_child(c)
	await c._run(camera, attacker, defender, f, events, terrain, night_tint)
	c.queue_free()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

# --- Flow ------------------------------------------------------------------

func _run(camera: Camera2D, attacker: Unit, defender: Unit, f: Dictionary, events: Array, terrain: int, night_tint) -> void:
	_units = {"atk": attacker, "def": defender}
	_ranged = CombatMath.distance(attacker.grid_position, defender.grid_position) > 1
	if night_tint != null:
		_night_tint = night_tint
	_build(attacker, defender, f, terrain, night_tint != null)

	# Into the fight: the map camera pushes in on the pair as the screen goes dark
	var cam_pos := camera.position
	var cam_zoom := camera.zoom
	var mid: Vector2 = (attacker.position + defender.position) / 2.0 + Vector2.ONE * Constants.GRID_CELL_SIZE / 2.0
	var push := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	push.tween_property(camera, "position", mid, 0.38)
	push.tween_property(camera, "zoom", cam_zoom * 2.2, 0.38)
	push.tween_property(_fade, "modulate:a", 1.0, 0.22).set_delay(0.16)
	await push.finished
	_world.show()
	_hint.show()
	for p in _plates.values():
		p.show()
	await _tween(_fade, "modulate:a", 0.0, 0.28).finished

	# Fighters slide the last step onto their marks
	await _wait(0.25)
	for e in events:
		await _play_strike(e)
		if not is_inside_tree():
			return
	await _wait(0.7)

	# And back out to the map
	await _tween(_fade, "modulate:a", 1.0, 0.25).finished
	_world.hide()
	_hint.hide()
	for p in _plates.values():
		p.hide()
	camera.position = cam_pos
	camera.zoom = cam_zoom
	Engine.time_scale = 1.0
	await _tween(_fade, "modulate:a", 0.0, 0.25).finished

func _input(event: InputEvent) -> void:
	var press: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed)
	if press:
		Engine.time_scale = SKIP_SPEED
		_hint.text = "Speeding up…"
	if press or event is InputEventMouse:
		get_viewport().set_input_as_handled()

# --- One strike ------------------------------------------------------------

func _play_strike(e: Dictionary) -> void:
	var side: String = e.side
	var other := "def" if side == "atk" else "atk"
	var striker: Fighter = _fighters[side]
	var target: Fighter = _fighters[other]
	var shoots := striker.style == "shoot"

	if e.crit:
		await _crit_windup(striker)
	if shoots:
		await striker.play("windup", "")
		striker.play("strike")
		await _shoot(striker, target)
	else:
		await _close_in(striker, target)
		striker.play("strike")
		_slash(striker, target)
		await _wait(BattleFigure.STRIKE_LAND)

	var hp_after: int = e.def_hp if side == "atk" else e.atk_hp
	if not e.hit:
		_popup(target, "MISS", Color(0.85, 0.85, 0.8), 40)
		await _dodge(target, striker.dir)
	else:
		await _impact(target, striker.dir, e, hp_after <= 0)
		_plates[other].set_hp(hp_after)

	await striker.finish()
	if not shoots:
		await striker.play("recover", "")
		await _return_home(striker)
	if hp_after <= 0:
		await _fall(target)
	await _wait(0.28)

## Run up until the target is in reach of the weapon, and wind up
func _close_in(striker: Fighter, target: Fighter) -> void:
	var reach: float = BattleFigure.REACH[striker.style] * PX + STANDOFF
	var mark: float = target.t - striker.dir * reach / striker.length
	var secs := clampf(absf(mark - striker.t) * striker.length / 1100.0, 0.12, 0.4)
	striker.loop("run")
	await _tween(striker, "t", mark, secs, Tween.TRANS_QUAD, Tween.EASE_IN).finished
	await striker.play("windup", "")

func _return_home(striker: Fighter) -> void:
	striker.sprite.flip_h = striker.dir > 0     # turn to run back
	striker.loop("run")
	var secs := clampf(absf(striker.home_t - striker.t) * striker.length / 1000.0, 0.12, 0.4)
	await _tween(striker, "t", striker.home_t, secs, Tween.TRANS_QUAD, Tween.EASE_OUT).finished
	striker.sprite.flip_h = striker.dir < 0
	striker.loop("idle")

## Loose a bolt across the field
func _shoot(striker: Fighter, target: Fighter) -> void:
	var arrow := Arrow.new()
	arrow.position = striker.position + Vector2(striker.dir * 70.0, -170.0) * striker.scale.x
	var to := target.position + Vector2(-striker.dir * 20.0, -180.0) * target.scale.x
	arrow.rotation = (to - arrow.position).angle()
	arrow.scale = Vector2.ONE * lerpf(striker.scale.x, target.scale.x, 0.5)
	_world.add_child(arrow)
	var secs := arrow.position.distance_to(to) / 2400.0
	await _tween(arrow, "position", to, secs, Tween.TRANS_LINEAR).finished
	arrow.queue_free()

func _impact(target: Fighter, from_dir: float, e: Dictionary, fatal: bool) -> void:
	var heavy: bool = e.crit
	target.play("hit", "" if fatal else "idle")
	target.set_flash(1.0)
	var fade := create_tween()
	fade.tween_method(target.set_flash, 1.0, 0.0, 0.22)
	if heavy:
		_flash.modulate.a = 0.75
		_tween(_flash, "modulate:a", 0.0, 0.35)
	_shake(16.0 if heavy else (4.0 if e.damage == 0 else 8.0))
	if e.damage == 0:
		_popup(target, "NO DAMAGE", Color(0.8, 0.8, 0.85), 34)
	elif heavy:
		_popup(target, "CRITICAL  %d" % e.damage, Color(1.0, 0.82, 0.3), 52)
	else:
		_popup(target, str(e.damage), Color(1.0, 0.94, 0.86), 48)
	var knock := create_tween().set_trans(Tween.TRANS_QUAD)
	knock.tween_property(target, "t", target.home_t + from_dir * (40.0 if heavy else 22.0) / target.length, 0.07).set_ease(Tween.EASE_OUT)
	knock.tween_property(target, "t", target.home_t, 0.24).set_ease(Tween.EASE_IN_OUT)
	await knock.finished

## A quick hop back out of the blow, leaving a fading after-image
func _dodge(target: Fighter, from_dir: float) -> void:
	var ghost := Sprite2D.new()
	ghost.texture = target.sprite.texture
	ghost.centered = false
	ghost.offset = target.sprite.offset
	ghost.flip_h = target.sprite.flip_h
	ghost.scale = target.sprite.scale * target.scale
	ghost.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ghost.position = target.position
	ghost.modulate = Color(1, 1, 1, 0.45)
	_world.add_child(ghost)
	_world.move_child(ghost, target.get_index())
	_tween(ghost, "modulate:a", 0.0, 0.35).finished.connect(ghost.queue_free)
	target.play("dodge")
	var hop := create_tween().set_parallel(true)
	hop.tween_property(target, "t", target.home_t + from_dir * 70.0 / target.length, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hop.tween_property(target, "lift", 26.0, 0.06).set_ease(Tween.EASE_OUT)
	hop.tween_property(target, "lift", 0.0, 0.06).set_delay(0.06).set_ease(Tween.EASE_IN)
	await hop.finished
	await _wait(0.15)
	await _tween(target, "t", target.home_t, 0.2, Tween.TRANS_QUAD, Tween.EASE_IN_OUT).finished

## The striker gathers itself: the field darkens, it glows, then it strikes
func _crit_windup(striker: Fighter) -> void:
	_tween(_dim, "modulate:a", 0.6, 0.15)
	striker.z_index = 5
	var glow := create_tween()
	for i in 2:
		glow.tween_method(striker.set_flash, 0.0, 0.7, 0.12)
		glow.tween_method(striker.set_flash, 0.7, 0.0, 0.12)
	await glow.finished
	await _tween(_dim, "modulate:a", 0.0, 0.12).finished
	striker.z_index = 0

## Down on one knee, then gone
func _fall(target: Fighter) -> void:
	await target.play("fall", "")
	await _wait(0.15)
	target.set_flash(0.8)
	var go := create_tween().set_parallel(true)
	go.tween_property(target, "modulate:a", 0.0, 0.8)
	go.tween_property(target, "lift", -12.0, 0.8)
	go.tween_method(target.set_flash, 0.8, 0.2, 0.8)
	await go.finished

# --- Effects ---------------------------------------------------------------

func _slash(striker: Fighter, target: Fighter) -> void:
	var s := Slash.new()
	s.position = target.position + Vector2(-striker.dir * 50.0, -160.0) * target.scale.x
	s.scale = Vector2(striker.dir, 1.0) * 1.2 * target.scale.x
	s.tint = striker.team
	_world.add_child(s)
	var t := create_tween()
	t.tween_property(s, "progress", 1.0, 0.1)
	t.tween_property(s, "modulate:a", 0.0, 0.18)
	t.finished.connect(s.queue_free)

func _popup(target: Fighter, text: String, color: Color, size: int) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Fonts.serif())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.04))
	l.add_theme_constant_override("outline_size", 12)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(400, size + 20)
	l.pivot_offset = l.size / 2.0
	l.position = target.position + Vector2(-200, -390 * target.scale.x)
	l.scale = Vector2(1.5, 1.5)
	_world.add_child(l)
	var t := create_tween()
	t.tween_property(l, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(0.45)
	t.set_parallel(true)
	t.tween_property(l, "position:y", l.position.y - 30.0, 0.4)
	t.tween_property(l, "modulate:a", 0.0, 0.4)
	t.finished.connect(l.queue_free)

func _shake(amount: float) -> void:
	var t := create_tween()
	for i in 5:
		var k := amount * (1.0 - i / 5.0)
		t.tween_property(_world, "position", Vector2(randf_range(-k, k), randf_range(-k, k) * 0.6), 0.03)
	t.tween_property(_world, "position", Vector2.ZERO, 0.04)

func _tween(obj: Object, prop: String, to: Variant, secs: float, trans := Tween.TRANS_QUAD, ease := Tween.EASE_IN_OUT) -> Tween:
	var t := create_tween()
	t.tween_property(obj, prop, to, secs).set_trans(trans).set_ease(ease)
	return t

func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout

# --- Building --------------------------------------------------------------

func _build(attacker: Unit, defender: Unit, f: Dictionary, terrain: int, night: bool) -> void:
	_world = Node2D.new()
	_world.hide()
	add_child(_world)

	var back := Sprite2D.new()
	back.texture = _backdrop(terrain, night)
	back.centered = false
	back.scale = Vector2(PX, PX)
	back.position = Vector2(-(ART.x * PX - 1280) / 2.0, 0)
	if night:
		back.modulate = _night_tint
	_world.add_child(back)
	# Darkens the landscape (not the fighters) while someone gathers for a critical
	_dim = ColorRect.new()
	_dim.color = Color(0.02, 0.01, 0.03)
	_dim.size = Vector2(1300, 740)
	_dim.position = Vector2(-10, -10)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.modulate.a = 0.0
	_world.add_child(_dim)

	# The party near, whoever is attacking; the far figure goes in first, behind
	var sides := ["atk", "def"]
	if _units.atk.is_player_controlled:
		sides.reverse()
	for side in sides:
		var u: Unit = _units[side]
		var fighter := Fighter.new()
		var dir := 1.0 if u.is_player_controlled else -1.0
		fighter.setup(BattleFigure.config_for(u), BattleFigure.view_for(u), dir,
			Color.WHITE.lerp(_night_tint, 0.45) if night else Color.WHITE, _flash_material())
		fighter.team = u.team_color()
		fighter.line(NEAR[_ranged], FAR[_ranged], LENGTH[_ranged], FAR_SCALE)
		fighter.home_t = 0.0 if u.is_player_controlled else 1.0
		fighter.t = fighter.home_t
		_world.add_child(fighter)
		_fighters[side] = fighter

	for side in ["atk", "def"]:
		var u: Unit = _units[side]
		var plate := Plate.new()
		var s: Dictionary = f[side]
		var shows: bool = side == "atk" or f.def.counters
		plate.setup(u, s if shows else {}, PLATE_H)
		plate.position = Vector2(1280 - 24 - plate.size.x, 720 - PLATE_H - 14) if u.is_player_controlled else Vector2(24, 14)
		plate.hide()
		add_child(plate)
		_plates[side] = plate
	_flash = _full_rect(Color(1, 0.98, 0.92))
	_flash.modulate.a = 0.0
	_hint = Label.new()
	_hint.text = "Enter: speed up"
	_hint.add_theme_font_override("font", Fonts.serif_italic())
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.position = Vector2(1120, 14)
	_hint.hide()
	add_child(_hint)
	_fade = _full_rect(Color.BLACK)
	_fade.modulate.a = 0.0

func _full_rect(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.size = Vector2(1280, 720)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r

static func _flash_material() -> ShaderMaterial:
	if _flash_shader == null:
		_flash_shader = Shader.new()
		_flash_shader.code = """
shader_type canvas_item;
uniform float flash : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	COLOR = vec4(mix(c.rgb, vec3(1.0, 0.98, 0.92), flash), c.a);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _flash_shader
	return m

## The landscape behind the fight, painted at art resolution from the ground the
## defender stands on: grass, road or forest; by day or by night
static func _backdrop(terrain: int, night: bool) -> ImageTexture:
	var look := "grass"
	match terrain:
		Constants.TerrainType.FOREST: look = "forest"
		Constants.TerrainType.ROAD: look = "road"
	var key := "%s_%s" % [look, night]
	if _backdrops.has(key):
		return _backdrops[key]

	var img := Image.create(ART.x, ART.y, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var sky: Array = SKY_NIGHT if night else SKY_DAY
	var bayer := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]

	# Sky: a dithered gradient down to a hazy horizon
	for y in HORIZON:
		for x in ART.x:
			var t := float(y) / HORIZON
			var band := floorf(t * 9.0 + bayer[(y % 4) * 4 + x % 4] / 16.0) / 9.0
			img.set_pixel(x, y, sky[0].lerp(sky[1], band))
	if night:
		for i in 90:
			var p := Vector2i(rng.randi_range(0, ART.x - 1), rng.randi_range(0, HORIZON - 28))
			img.set_pixel(p.x, p.y, Color(1, 1, 0.92).lerp(sky[0], rng.randf_range(0.0, 0.6)))
		_disc(img, Vector2(336, 32), 12.0, Color("#e8e2c8"))
		_disc(img, Vector2(340, 30), 10.0, Color("#e8e2c8").lerp(sky[0], 0.15))
	else:
		_disc(img, Vector2(88, 44), 18.0, sky[1].lerp(Color.WHITE, 0.45), 0.6)

	# Two ranges of hills, the far one lost in haze
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.015
	var far: Color = sky[1].lerp(Color("#3c4a5c"), 0.45)
	var near: Color = GROUND.grass.darkened(0.35).lerp(sky[1], 0.35)
	if night:
		far = sky[1].lerp(Color("#0d1120"), 0.4)
		near = Color("#18201c")
	for x in ART.x:
		var h_far := int(HORIZON - 28 + noise.get_noise_1d(x) * 14.0)
		var h_near := int(HORIZON - 10 + noise.get_noise_1d(x + 800.0) * 8.0)
		for y in range(h_far, HORIZON):
			img.set_pixel(x, y, far)
		for y in range(h_near, HORIZON):
			img.set_pixel(x, y, near)

	# The ground, hazier toward the horizon, speckled and tufted
	var base: Color = GROUND[look] if look != "road" else GROUND.grass
	var grain := FastNoiseLite.new()
	grain.seed = rng.randi()
	grain.frequency = 0.125
	for y in range(HORIZON, ART.y):
		var depth := float(y - HORIZON) / (ART.y - HORIZON)
		for x in ART.x:
			var c: Color = base
			if look == "road":
				var off := absf(x - _road_x(y))
				var half := _road_half(y)
				if off <= half:
					c = GROUND.road
					if absf(off - half * 0.42) <= maxf(0.6, half * 0.05):
						c = c.darkened(0.18)
			var n := grain.get_noise_2d(x * 1.0, y * 2.2)  # stretched flat, like distance
			if n > 0.45:
				c = c.lightened(0.08)
			elif n < -0.45:
				c = c.darkened(0.12)
			c = c.lerp(sky[1], pow(1.0 - depth, 3.0) * 0.45)
			img.set_pixel(x, y, c)
	for i in 150:
		var p := Vector2i(rng.randi_range(1, ART.x - 2), rng.randi_range(HORIZON + 6, ART.y - 2))
		if look == "road" and absf(p.x - _road_x(p.y)) <= _road_half(p.y) + 1.0:
			continue
		# Tufts grow with nearness
		var tall := 1 + int(2.0 * float(p.y - HORIZON) / (ART.y - HORIZON) + 0.5)
		var tuft := base.darkened(0.25)
		for k in tall + 1:
			img.set_pixel(clampi(p.x + (rng.randi_range(-1, 1) if k == tall else 0), 0, ART.x - 1), p.y - k, tuft.lightened(0.05 * k))

	# A forest: a far row of trees along the horizon and a near one at each edge
	if look == "forest":
		for x in range(-16, ART.x, 22):
			_blend(img, WorldArt._tree(rng.randi_range(0, 5)), Vector2i(x + rng.randi_range(-6, 6), HORIZON - 42 + rng.randi_range(-4, 4)))
		for x in [-36, 8, ART.x - 68, ART.x - 28]:
			var tree: Image = WorldArt._tree(rng.randi_range(0, 5)).duplicate()
			tree.resize(80, 92, Image.INTERPOLATE_NEAREST)
			# Nearer, so standing further down the field
			_blend(img, tree, Vector2i(x, HORIZON - 40 + rng.randi_range(0, 14)))

	var tex := ImageTexture.create_from_image(img)
	_backdrops[key] = tex
	return tex

## The road runs along the fight's line, narrowing into the distance (art pixels)
static func _road_x(y: float) -> float:
	var a: Vector2 = NEAR[false] / PX
	var b: Vector2 = FAR[false] / PX
	return a.x + (y - a.y) * (b.x - a.x) / (b.y - a.y)

static func _road_half(y: float) -> float:
	return maxf(0.0, (y - HORIZON) * 0.3)

static func _disc(img: Image, c: Vector2, r: float, color: Color, alpha: float = 1.0) -> void:
	for y in range(int(c.y - r), int(c.y + r) + 1):
		for x in range(int(c.x - r), int(c.x + r) + 1):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() \
					and Vector2(x + 0.5, y + 0.5).distance_to(c) <= r:
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(color, alpha))

static func _blend(img: Image, src: Image, at: Vector2i) -> void:
	img.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), at)

# --- Pieces ----------------------------------------------------------------

## One combatant: a BattleFigure, played one animation at a time. loop() keeps an
## animation cycling (idle, run); play() runs one through, then loops `then`.
class Fighter extends Node2D:
	signal anim_done
	var sprite: Sprite2D
	var dir: float = 1.0          # +1 faces right
	var team: Color = Color.WHITE
	var cfg: Dictionary
	var style: String
	var view: int = 0
	## Where along the fight's line it stands: 0 the party's mark, 1 the enemy's
	var t: float = 0.0:
		set(v):
			t = v
			_place()
	var home_t: float = 0.0
	## Off the ground (hops), in screen pixels at near size
	var lift: float = 0.0:
		set(v):
			lift = v
			_place()
	var length: float = 560.0
	var _a: Vector2
	var _b: Vector2
	var _far_scale: float = 1.0
	var _frames: Array = []
	var _i: int = 0
	var _left: float = 0.0
	var _then: String = ""        # "" holds the last frame
	var _looping: bool = true
	var _playing: bool = false

	func setup(c: Dictionary, v: int, facing: float, tint: Color, mat: ShaderMaterial) -> void:
		cfg = c
		view = v
		style = BattleFigure.style_of(c)
		dir = facing
		sprite = Sprite2D.new()
		var fs := BattleFigure.FS
		sprite.centered = false
		sprite.offset = Vector2(-fs.x / 2.0, -(fs.y - CharacterArt.FEET_GAP))
		sprite.scale = Vector2(ClashScene.PX, ClashScene.PX)
		sprite.flip_h = dir < 0
		sprite.material = mat
		sprite.modulate = tint
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(sprite)
		loop("idle")
		_left = randf() * _left       # so two idle figures don't breathe in step

	func line(a: Vector2, b: Vector2, len: float, far_scale: float) -> void:
		_a = a
		_b = b
		length = len
		_far_scale = far_scale
		_place()

	func _place() -> void:
		var k := lerpf(1.0, _far_scale, t)
		scale = Vector2(k, k)
		position = _a.lerp(_b, t) + Vector2(0, -lift * k)

	func loop(name: String) -> void:
		_start(name, true)

	## Play `name` once and wait for it, then loop `then` ("" holds the last frame)
	func play(name: String, then: String = "idle") -> void:
		_start(name, false)
		_then = then
		await anim_done

	## Wait out whatever is playing
	func finish() -> void:
		if _playing:
			await anim_done

	func _start(name: String, looping: bool) -> void:
		_frames = BattleFigure.anim(cfg, name, view)
		_i = 0
		_looping = looping
		_playing = not looping
		_left = _frames[0].time
		sprite.texture = _frames[0].tex

	func set_flash(v: float) -> void:
		(sprite.material as ShaderMaterial).set_shader_parameter("flash", v)

	func _process(delta: float) -> void:
		if _frames.is_empty():
			return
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
			_left += _frames[_i].time
			sprite.texture = _frames[_i].tex

	func _draw() -> void:
		# A soft shadow under the feet
		draw_set_transform(Vector2(0, -4), 0.0, Vector2(1.0, 0.24))
		draw_circle(Vector2.ZERO, 84.0, Color(0.03, 0.02, 0.05, 0.3))
		draw_circle(Vector2.ZERO, 56.0, Color(0.03, 0.02, 0.05, 0.25))

## A plate at the bottom of the screen for one side
class Plate extends PanelContainer:
	var _hp_label: Label
	var _bar: HpBar

	func setup(u: Unit, s: Dictionary, h: float) -> void:
		var party := u.is_player_controlled
		add_theme_stylebox_override("panel", PaperArt.vellum(22))
		theme = MenuStyle.theme()
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(560, h)
		size = custom_minimum_size
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		add_child(box)

		var top := HBoxContainer.new()
		box.add_child(top)
		var name_l := MenuStyle.label(u.stats.unit_name, 24, Unit.PARTY_COLOR.darkened(0.45) if party else MenuStyle.RUBRIC)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name_l)
		var weapon := Label.new()
		weapon.text = u.stats.weapon_name
		weapon.add_theme_font_override("font", Fonts.serif_italic())
		weapon.add_theme_font_size_override("font_size", 18)
		weapon.add_theme_color_override("font_color", MenuStyle.MUTED)
		top.add_child(weapon)

		var hp_row := HBoxContainer.new()
		hp_row.add_theme_constant_override("separation", 12)
		box.add_child(hp_row)
		hp_row.add_child(MenuStyle.label("HP", 16, MenuStyle.MUTED))
		_hp_label = MenuStyle.label(str(u.stats.current_hp), 26)
		_hp_label.custom_minimum_size.x = 40
		hp_row.add_child(_hp_label)
		_bar = HpBar.new()
		_bar.setup(u.stats.max_hp, u.stats.current_hp, u.team_color())
		_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hp_row.add_child(_bar)

		var stats := MenuStyle.label("", 17)
		if s.is_empty():
			stats.text = "Can't strike back"
			stats.add_theme_color_override("font_color", MenuStyle.MUTED)
		else:
			var dmg := "%d ×%d" % [s.damage, s.count] if s.count > 1 else str(s.damage)
			stats.text = "Hit %d     Dmg %s     Crit %d" % [s.hit, dmg, s.crit]
		box.add_child(stats)

	func set_hp(hp: int) -> void:
		_hp_label.text = str(hp)
		_bar.drain_to(hp)

## HP as a bar ruled in ink, with a tick every 5 points; a pale ghost lingers
## where the HP was, then drains after it
class HpBar extends Control:
	var max_hp: int = 1
	var value: float = 1.0
	var ghost: float = 1.0
	var color: Color

	func setup(mx: int, hp: int, c: Color) -> void:
		max_hp = max(1, mx)
		value = hp
		ghost = hp
		color = c
		custom_minimum_size = Vector2(0, 22)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func drain_to(hp: int) -> void:
		var t := create_tween()
		t.tween_property(self, "value", float(hp), 0.18)
		t.tween_interval(0.25)
		t.tween_property(self, "ghost", float(hp), 0.35)

	## Filling (a heal): the new HP shows pale at once, the bar grows into it
	func fill_to(hp: int) -> void:
		ghost = float(hp)
		var t := create_tween()
		t.tween_interval(0.15)
		t.tween_property(self, "value", float(hp), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.16, 0.11, 0.08))
		var inner := r.grow(-3)
		var w := inner.size.x
		draw_rect(Rect2(inner.position, Vector2(w * ghost / max_hp, inner.size.y)), Color(0.95, 0.88, 0.7))
		draw_rect(Rect2(inner.position, Vector2(w * value / max_hp, inner.size.y)), color.darkened(0.15))
		draw_rect(Rect2(inner.position, Vector2(w * value / max_hp, 3)), color.lightened(0.3))
		for i in range(5, max_hp, 5):
			var x := inner.position.x + w * i / max_hp
			draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), Color(0.16, 0.11, 0.08, 0.7), 2.0)

## A sweep of steel: a crescent that opens across the target
class Slash extends Node2D:
	var progress: float = 0.0:
		set(v):
			progress = v
			queue_redraw()
	var tint: Color = Color.WHITE

	func _draw() -> void:
		var pts := PackedVector2Array()
		var start := -1.9
		var end := start + 2.6 * progress
		var steps := 18
		for i in steps + 1:
			var a := lerpf(start, end, float(i) / steps)
			pts.append(Vector2(cos(a), sin(a)) * 110.0)
		for i in range(steps, -1, -1):
			var a := lerpf(start, end, float(i) / steps)
			var thick := 18.0 * sin(PI * float(i) / steps)
			pts.append(Vector2(cos(a), sin(a)) * (110.0 - thick))
		if pts.size() >= 3 and progress > 0.02:
			draw_colored_polygon(pts, Color(1, 0.98, 0.9, 0.95))
			draw_polyline(pts.slice(0, steps + 1), tint.lightened(0.4), 3.0)

## An arrow in flight
class Arrow extends Node2D:
	func _draw() -> void:
		draw_line(Vector2(-46, 0), Vector2(0, 0), Color("#6b4a2e"), 4.0)
		draw_colored_polygon(PackedVector2Array([Vector2(12, 0), Vector2(-2, -6), Vector2(-2, 6)]), Color("#cfcfd6"))
		draw_line(Vector2(-46, 0), Vector2(-36, -6), Color("#e8e2c8"), 3.0)
		draw_line(Vector2(-46, 0), Vector2(-36, 6), Color("#e8e2c8"), 3.0)
