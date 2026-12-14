extends CanvasLayer
class_name ClashScene

## The close-up of a fight. The map zooms in on the two units, cuts to a side-on view
## of them facing each other across a landscape painted from the ground they fight on,
## plays the exchange blow by blow, and cuts back. The exchange is rolled before this
## starts (CombatMath.resolve); this only shows it.
##
##   party on the left, facing right · enemy on the right, facing left
##   a plate for each along the bottom: name, weapon, HP bar, hit / damage / crit
##
## Everything is pixel art at PX screen pixels per art pixel, like the battle map.
## Press Enter, Space, Esc or click to speed it up.

const PX := 6
const ART := Vector2i(214, 120)      # backdrop size in art pixels
const HORIZON := 60                  # art row where sky meets ground
const GROUND_Y := 92                 # art row the fighters stand on
const PLATE_H := 132
const SKIP_SPEED := 4.0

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

	if e.crit:
		await _crit_windup(striker)
	if _ranged:
		await _shoot(striker, target)
	else:
		await _close_in(striker, target)

	var hp_after: int = e.def_hp if side == "atk" else e.atk_hp
	if not e.hit:
		_popup(target, "MISS", Color(0.85, 0.85, 0.8), 40)
		await _dodge(target, striker.dir)
	else:
		await _impact(target, striker.dir, e)
		_plates[other].set_hp(hp_after)

	if not _ranged:
		await _wait(0.12)
		await _return_home(striker)
	if hp_after <= 0:
		await _fall(target)
	await _wait(0.28)

## Walk up to the target, wind up, and swing
func _close_in(striker: Fighter, target: Fighter) -> void:
	var reach := target.position.x - striker.dir * 200.0
	striker.walking = true
	await _tween(striker, "position:x", reach, 0.3, Tween.TRANS_QUAD, Tween.EASE_IN).finished
	striker.walking = false
	await _tween(striker, "position:x", reach - striker.dir * 14.0, 0.08).finished
	_slash(striker, target)
	await _tween(striker, "position:x", reach + striker.dir * 22.0, 0.06, Tween.TRANS_EXPO, Tween.EASE_OUT).finished

func _return_home(striker: Fighter) -> void:
	striker.sprite.flip_h = striker.dir > 0     # turn to walk back
	striker.walking = true
	await _tween(striker, "position:x", striker.home.x, 0.3, Tween.TRANS_QUAD, Tween.EASE_OUT).finished
	striker.walking = false
	striker.sprite.flip_h = striker.dir < 0

## Draw back and loose an arrow across the field
func _shoot(striker: Fighter, target: Fighter) -> void:
	await _tween(striker, "position:x", striker.home.x - striker.dir * 12.0, 0.14).finished
	var arrow := Arrow.new()
	arrow.position = striker.position + Vector2(striker.dir * 40.0, -110.0)
	arrow.scale.x = striker.dir
	_world.add_child(arrow)
	_tween(striker, "position:x", striker.home.x, 0.12)
	await _tween(arrow, "position", target.position + Vector2(-striker.dir * 30.0, -110.0), 0.22, Tween.TRANS_LINEAR).finished
	arrow.queue_free()

func _impact(target: Fighter, from_dir: float, e: Dictionary) -> void:
	var heavy: bool = e.crit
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
	knock.tween_property(target, "position:x", target.home.x + from_dir * (34.0 if heavy else 18.0), 0.07).set_ease(Tween.EASE_OUT)
	knock.tween_property(target, "position:x", target.home.x, 0.24).set_ease(Tween.EASE_IN_OUT)
	await knock.finished

## A quick hop back out of the blow, leaving a fading after-image
func _dodge(target: Fighter, from_dir: float) -> void:
	var ghost := Sprite2D.new()
	ghost.texture = target.sprite.texture
	ghost.hframes = target.sprite.hframes
	ghost.vframes = target.sprite.vframes
	ghost.frame = target.sprite.frame
	ghost.centered = false
	ghost.offset = target.sprite.offset
	ghost.flip_h = target.sprite.flip_h
	ghost.scale = target.sprite.scale
	ghost.position = target.position
	ghost.modulate = Color(1, 1, 1, 0.45)
	_world.add_child(ghost)
	_world.move_child(ghost, target.get_index())
	_tween(ghost, "modulate:a", 0.0, 0.35).finished.connect(ghost.queue_free)
	var hop := create_tween().set_parallel(true)
	hop.tween_property(target, "position:x", target.home.x + from_dir * 60.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hop.tween_property(target, "position:y", target.home.y - 22.0, 0.06).set_ease(Tween.EASE_OUT)
	hop.tween_property(target, "position:y", target.home.y, 0.06).set_delay(0.06).set_ease(Tween.EASE_IN)
	await hop.finished
	await _wait(0.15)
	await _tween(target, "position:x", target.home.x, 0.2, Tween.TRANS_QUAD, Tween.EASE_IN_OUT).finished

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

func _fall(target: Fighter) -> void:
	await _wait(0.2)
	target.set_flash(0.8)
	var go := create_tween().set_parallel(true)
	go.tween_property(target, "modulate:a", 0.0, 0.8)
	go.tween_property(target, "position:y", target.home.y + 12.0, 0.8)
	go.tween_method(target.set_flash, 0.8, 0.2, 0.8)
	await go.finished

# --- Effects ---------------------------------------------------------------

func _slash(striker: Fighter, target: Fighter) -> void:
	var s := Slash.new()
	s.position = target.position + Vector2(-striker.dir * 70.0, -80.0)
	s.scale.x = striker.dir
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
	l.position = target.home + Vector2(-200, -290)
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

	# Party on the left, whoever is attacking
	var spread := 280.0 if _ranged else 220.0
	var ground := GROUND_Y * PX
	for side in ["atk", "def"]:
		var u: Unit = _units[side]
		var fighter := Fighter.new()
		var dir := 1.0 if u.is_player_controlled else -1.0
		fighter.setup(u.sprite_kind, dir, Color.WHITE.lerp(_night_tint, 0.45) if night else Color.WHITE, _flash_material())
		fighter.team = u.team_color()
		fighter.home = Vector2(640.0 - dir * spread, ground)
		fighter.position = fighter.home
		_world.add_child(fighter)
		_fighters[side] = fighter

	for side in ["atk", "def"]:
		var u: Unit = _units[side]
		var plate := Plate.new()
		var s: Dictionary = f[side]
		var shows: bool = side == "atk" or f.def.counters
		plate.setup(u, s if shows else {}, PLATE_H)
		plate.position = Vector2(24 if u.is_player_controlled else 1280 - 24 - plate.size.x, 720 - PLATE_H - 14)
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
		for i in 46:
			var p := Vector2i(rng.randi_range(0, ART.x - 1), rng.randi_range(0, HORIZON - 14))
			img.set_pixel(p.x, p.y, Color(1, 1, 0.92).lerp(sky[0], rng.randf_range(0.0, 0.6)))
		_disc(img, Vector2(168, 16), 6.0, Color("#e8e2c8"))
		_disc(img, Vector2(170, 15), 5.0, Color("#e8e2c8").lerp(sky[0], 0.15))
	else:
		_disc(img, Vector2(44, 22), 9.0, sky[1].lerp(Color.WHITE, 0.45), 0.6)

	# Two ranges of hills, the far one lost in haze
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.03
	var far: Color = sky[1].lerp(Color("#3c4a5c"), 0.45)
	var near: Color = GROUND.grass.darkened(0.35).lerp(sky[1], 0.35)
	if night:
		far = sky[1].lerp(Color("#0d1120"), 0.4)
		near = Color("#18201c")
	for x in ART.x:
		var h_far := int(46 + noise.get_noise_1d(x) * 7.0)
		var h_near := int(55 + noise.get_noise_1d(x + 400.0) * 4.0)
		for y in range(h_far, HORIZON):
			img.set_pixel(x, y, far)
		for y in range(h_near, HORIZON):
			img.set_pixel(x, y, near)

	# The ground, hazier toward the horizon, speckled and tufted
	var base: Color = GROUND[look] if look != "road" else GROUND.grass
	var grain := FastNoiseLite.new()
	grain.seed = rng.randi()
	grain.frequency = 0.25
	for y in range(HORIZON, ART.y):
		var depth := float(y - HORIZON) / (ART.y - HORIZON)
		for x in ART.x:
			var c: Color = base
			if look == "road" and y >= GROUND_Y - 12 and y <= GROUND_Y + 10:
				c = GROUND.road
				if y == GROUND_Y - 5 or y == GROUND_Y + 5:
					c = c.darkened(0.18)
			var n := grain.get_noise_2d(x * 1.0, y * 2.2)
			if n > 0.45:
				c = c.lightened(0.08)
			elif n < -0.45:
				c = c.darkened(0.12)
			c = c.lerp(sky[1], pow(1.0 - depth, 3.0) * 0.45)
			img.set_pixel(x, y, c)
	for i in 70:
		var p := Vector2i(rng.randi_range(0, ART.x - 1), rng.randi_range(HORIZON + 8, ART.y - 2))
		if look == "road" and abs(p.y - GROUND_Y) <= 12:
			continue
		var tuft := base.darkened(0.25)
		img.set_pixel(p.x, p.y, tuft)
		img.set_pixel(p.x, p.y - 1, tuft.lightened(0.1))

	# A forest: a far row of trees along the horizon and a near one at each edge
	if look == "forest":
		for x in range(-8, ART.x, 11):
			var tree: Image = WorldArt._tree(rng.randi_range(0, 5)).duplicate()
			tree.resize(20, 23, Image.INTERPOLATE_NEAREST)
			_blend(img, tree, Vector2i(x + rng.randi_range(-3, 3), HORIZON - 21 + rng.randi_range(-2, 2)))
		for x in [-18, 4, ART.x - 34, ART.x - 14]:
			_blend(img, WorldArt._tree(rng.randi_range(0, 5)), Vector2i(x, HORIZON - 30 + rng.randi_range(0, 6)))

	var tex := ImageTexture.create_from_image(img)
	_backdrops[key] = tex
	return tex

static func _disc(img: Image, c: Vector2, r: float, color: Color, alpha: float = 1.0) -> void:
	for y in range(int(c.y - r), int(c.y + r) + 1):
		for x in range(int(c.x - r), int(c.x + r) + 1):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() \
					and Vector2(x + 0.5, y + 0.5).distance_to(c) <= r:
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(color, alpha))

static func _blend(img: Image, src: Image, at: Vector2i) -> void:
	img.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), at)

# --- Pieces ----------------------------------------------------------------

## One combatant, drawn big from its map sprite sheet (the side-facing row)
class Fighter extends Node2D:
	var sprite: Sprite2D
	var dir: float = 1.0          # +1 faces right
	var home: Vector2
	var walking: bool = false
	var team: Color = Color.WHITE
	var _t: float = 0.0

	func setup(kind: String, facing: float, tint: Color, mat: ShaderMaterial) -> void:
		dir = facing
		sprite = Sprite2D.new()
		var fs := CharacterArt.frame_size(kind)
		sprite.texture = CharacterArt.get_sheet(kind)
		sprite.hframes = CharacterArt.COLS
		sprite.vframes = CharacterArt.ROWS
		sprite.centered = false
		sprite.offset = Vector2(-fs.x / 2.0, -CharacterArt.feet_y(kind))
		sprite.scale = Vector2(ClashScene.PX, ClashScene.PX)
		sprite.flip_h = dir < 0
		sprite.material = mat
		sprite.modulate = tint
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(sprite)
		_t = randf()

	func set_flash(v: float) -> void:
		(sprite.material as ShaderMaterial).set_shader_parameter("flash", v)

	func _process(delta: float) -> void:
		_t += delta
		var col := (2 + int(_t * 12.0) % 4) if walking else int(_t / 0.6) % 2
		sprite.frame = CharacterArt.ROW_SIDE * CharacterArt.COLS + col
		queue_redraw()

	func _draw() -> void:
		# A soft shadow under the feet
		draw_set_transform(Vector2(0, -4), 0.0, Vector2(1.0, 0.28))
		draw_circle(Vector2.ZERO, 54.0, Color(0.03, 0.02, 0.05, 0.35))
		draw_circle(Vector2.ZERO, 36.0, Color(0.03, 0.02, 0.05, 0.25))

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
