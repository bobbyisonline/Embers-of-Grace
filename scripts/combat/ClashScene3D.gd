extends CanvasLayer
class_name ClashScene3D

## The close-up of a fight, in 3D: what ClashScene shows, staged as a real scene.
## A battle uses it when its JSON has "clash_3d": true (Chapter 1, for now).
##
## The two fighters are Figure3D bodies posed by BattleFigure's key poses, on ground
## built by Stage3D from the defender's terrain and dressed by Scenery3D with what the
## battle's map holds (the village, the cart), under a real sun or moon; Elara's
## staff and Osric's relic light what's near them. The scene renders at the window's
## full resolution (View3D).
## The plates, popups and slashes are ClashScene's, drawn over it.
##
##   the camera stands about 40 degrees round from side-on, as in the 2D scene: the
##   party near, lower left, seen from behind; the enemy further off, upper right
##
## The flow (zoom in, strikes, zoom out) and timing follow ClashScene.

const HALF := {false: 2.1, true: 3.2} # metres from the middle to each mark (melee, ranged)
const STANDOFF := 0.25                # metres kept between a weapon's reach and its target
const CAM_FROM := Vector3(-4.3, 2.05, 5.6)
const CAM_AT := Vector3(0.55, 0.95, 0.0)
const CAM_FOV := 38.0

var _view: SubViewport
var _container: View3D
var _cam: Camera3D
var _sun: DirectionalLight3D
var _env: Environment
var _sun_energy: float
var _ambient: float
var _overlay: Node2D
var _fighters: Dictionary = {}        # "atk"/"def" -> Figure3D
var _plates: Dictionary = {}
var _units: Dictionary = {}
var _flash: ColorRect
var _fade: ColorRect
var _hint: Label
var _ranged: bool = false
var _drift: Tween
var _setting: Dictionary = {}         # what the battle's map holds (Scenery3D.setting_of)

## Zoom the map in on the fight, show it close up, and come back. The same call as
## ClashScene.play.
static func play(host: Node, camera: Camera2D, attacker: Unit, defender: Unit, f: Dictionary,
		events: Array, terrain: int, night_tint = null, setting: Dictionary = {}) -> void:
	var c := ClashScene3D.new()
	c.layer = 50
	c._setting = setting
	host.add_child(c)
	await c._run(camera, attacker, defender, f, events, terrain, night_tint)
	c.queue_free()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

# --- Flow ---------------------------------------------------------------------

func _run(camera: Camera2D, attacker: Unit, defender: Unit, f: Dictionary, events: Array, terrain: int, night_tint) -> void:
	_units = {"atk": attacker, "def": defender}
	_ranged = CombatMath.distance(attacker.grid_position, defender.grid_position) > 1
	_build(f, terrain, night_tint)

	var cam_pos := camera.position
	var cam_zoom := camera.zoom
	var mid: Vector2 = (attacker.position + defender.position) / 2.0 + Vector2.ONE * Constants.GRID_CELL_SIZE / 2.0
	var push := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	push.tween_property(camera, "position", mid, 0.38)
	push.tween_property(camera, "zoom", cam_zoom * 2.2, 0.38)
	push.tween_property(_fade, "modulate:a", 1.0, 0.22).set_delay(0.16)
	await push.finished
	_container.show()
	_hint.show()
	for p in _plates.values():
		p.show()
	# The camera eases in a little as the scene opens, then drifts while they fight
	_cam.position = CAM_FROM * 1.12
	_aim()
	var settle := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	settle.tween_method(_place_cam, 1.12, 1.0, 0.7)
	await _tween(_fade, "modulate:a", 0.0, 0.28).finished

	await _wait(0.25)
	_drift = create_tween().set_loops()
	_drift.tween_method(_place_cam, 1.0, 0.97, 2.5).set_trans(Tween.TRANS_SINE)
	_drift.tween_method(_place_cam, 0.97, 1.0, 2.5).set_trans(Tween.TRANS_SINE)
	for e in events:
		await _play_strike(e)
		if not is_inside_tree():
			return
	await _wait(0.7)

	await _tween(_fade, "modulate:a", 1.0, 0.25).finished
	_drift.kill()
	_container.hide()
	_hint.hide()
	for p in _plates.values():
		p.hide()
	camera.position = cam_pos
	camera.zoom = cam_zoom
	Engine.time_scale = 1.0
	await _tween(_fade, "modulate:a", 0.0, 0.25).finished

func _place_cam(k: float) -> void:
	_cam.position = CAM_AT + (CAM_FROM - CAM_AT) * k
	_aim()

func _aim() -> void:
	_cam.look_at(CAM_AT, Vector3.UP)

func _input(event: InputEvent) -> void:
	var press: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed)
	if press:
		Engine.time_scale = ClashScene.SKIP_SPEED
		_hint.text = "Speeding up…"
	if press or event is InputEventMouse:
		get_viewport().set_input_as_handled()

# --- One strike ---------------------------------------------------------------

func _play_strike(e: Dictionary) -> void:
	var side: String = e.side
	var other := "def" if side == "atk" else "atk"
	var striker: Figure3D = _fighters[side]
	var target: Figure3D = _fighters[other]
	var shoots := striker.style == "shoot"

	if e.crit:
		await _crit_windup(striker)
	if shoots:
		await striker.play("windup", "")
		striker.play("strike")
		await _shoot(striker, target)
	else:
		await _close_in(striker, target)
		# Hold the follow-through for "recover": going to idle in between pulls the blade
		# back, and recover then swings it forward again like a second blow
		striker.play("strike", "")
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

func _close_in(striker: Figure3D, target: Figure3D) -> void:
	var reach: float = BattleFigure.REACH[striker.style] * Figure3D.S + STANDOFF
	var mark: float = target.t - striker.dir * reach / striker.length
	var secs := clampf(absf(mark - striker.t) * striker.length / 7.0, 0.12, 0.4)
	striker.loop("run")
	await _tween(striker, "t", mark, secs, Tween.TRANS_QUAD, Tween.EASE_IN).finished
	await striker.play("windup", "")

func _return_home(striker: Figure3D) -> void:
	striker.turn_back(true)
	striker.loop("run")
	var secs := clampf(absf(striker.home_t - striker.t) * striker.length / 6.5, 0.12, 0.4)
	await _tween(striker, "t", striker.home_t, secs, Tween.TRANS_QUAD, Tween.EASE_OUT).finished
	striker.turn_back(false)
	striker.loop("idle")

## Loose a bolt across the field
func _shoot(striker: Figure3D, target: Figure3D) -> void:
	var bolt := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = 0.012
	m.bottom_radius = 0.012
	m.height = 0.55
	m.radial_segments = 4
	bolt.mesh = m
	bolt.material_override = Stage3D._toon(Color("#6b4a2e"))
	_view.add_child(bolt)
	var from := striker.chest() + Vector3(striker.dir * 0.5, 0.15, 0)
	var to := target.chest() - Vector3(striker.dir * 0.15, 0, 0)
	bolt.position = from
	bolt.look_at(to, Vector3.UP)
	bolt.rotate_object_local(Vector3.RIGHT, PI / 2.0)
	await _tween(bolt, "position", to, from.distance_to(to) / 16.0, Tween.TRANS_LINEAR).finished
	bolt.queue_free()

func _impact(target: Figure3D, from_dir: float, e: Dictionary, fatal: bool) -> void:
	var heavy: bool = e.crit
	target.play("hit", "" if fatal else "idle")
	target.set_flash(1.0)
	create_tween().tween_method(target.set_flash, 1.0, 0.0, 0.22)
	if e.damage > 0:
		_sparks(target.chest() - Vector3(from_dir * 0.2, 0, 0), heavy)
	if heavy:
		_flash.modulate.a = 0.75
		_tween(_flash, "modulate:a", 0.0, 0.35)
	_shake(0.12 if heavy else (0.03 if e.damage == 0 else 0.06))
	if e.damage == 0:
		_popup(target, "NO DAMAGE", Color(0.8, 0.8, 0.85), 34)
	elif heavy:
		_popup(target, "CRITICAL  %d" % e.damage, Color(1.0, 0.82, 0.3), 52)
	else:
		_popup(target, str(e.damage), Color(1.0, 0.94, 0.86), 48)
	var knock := create_tween().set_trans(Tween.TRANS_QUAD)
	knock.tween_property(target, "t", target.home_t + from_dir * (0.3 if heavy else 0.16) / target.length, 0.07).set_ease(Tween.EASE_OUT)
	knock.tween_property(target, "t", target.home_t, 0.24).set_ease(Tween.EASE_IN_OUT)
	await knock.finished

## A quick hop back out of the blow
func _dodge(target: Figure3D, from_dir: float) -> void:
	target.play("dodge")
	var hop := create_tween().set_parallel(true)
	hop.tween_property(target, "t", target.home_t + from_dir * 0.5 / target.length, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hop.tween_property(target, "lift", 0.2, 0.06).set_ease(Tween.EASE_OUT)
	hop.tween_property(target, "lift", 0.0, 0.06).set_delay(0.06).set_ease(Tween.EASE_IN)
	await hop.finished
	await _wait(0.15)
	await _tween(target, "t", target.home_t, 0.2, Tween.TRANS_QUAD, Tween.EASE_IN_OUT).finished

## The striker gathers itself: the light drains from the field, it glows, then strikes
func _crit_windup(striker: Figure3D) -> void:
	var dim := create_tween().set_parallel(true)
	dim.tween_property(_sun, "light_energy", _sun_energy * 0.25, 0.15)
	dim.tween_property(_env, "ambient_light_energy", _ambient * 0.3, 0.15)
	var glow := create_tween()
	for i in 2:
		glow.tween_method(striker.set_flash, 0.0, 0.7, 0.12)
		glow.tween_method(striker.set_flash, 0.7, 0.0, 0.12)
	await glow.finished
	var back := create_tween().set_parallel(true)
	back.tween_property(_sun, "light_energy", _sun_energy, 0.12)
	back.tween_property(_env, "ambient_light_energy", _ambient, 0.12)
	await back.finished

## Down on one knee, then gone
func _fall(target: Figure3D) -> void:
	await target.play("fall", "")
	await _wait(0.15)
	target.set_flash(0.8)
	var go := create_tween().set_parallel(true)
	go.tween_method(target.set_fade, 1.0, 0.0, 0.8)
	go.tween_property(target, "lift", -0.1, 0.8)
	go.tween_method(target.set_flash, 0.8, 0.2, 0.8)
	await go.finished
	target.hide()

# --- Effects ------------------------------------------------------------------

## Where a point in the scene lands on the screen
func _screen(p: Vector3) -> Vector2:
	return _container.to_canvas(_cam.unproject_position(p))

## How big something at `p` looks, relative to the party's mark
func _depth_scale(p: Vector3) -> float:
	var near := _cam.position.distance_to(Vector3(-HALF[_ranged], 1.0, 0))
	return clampf(near / maxf(_cam.position.distance_to(p), 0.1), 0.5, 1.4)

func _slash(striker: Figure3D, target: Figure3D) -> void:
	var s := ClashScene.Slash.new()
	var p := target.chest()
	var k := _depth_scale(p)
	s.position = _screen(p) + Vector2(-striker.dir * 30.0, -20.0) * k
	s.scale = Vector2(striker.dir, 1.0) * 1.1 * k
	s.tint = striker.team
	_overlay.add_child(s)
	var t := create_tween()
	t.tween_property(s, "progress", 1.0, 0.1)
	t.tween_property(s, "modulate:a", 0.0, 0.18)
	t.finished.connect(s.queue_free)

func _popup(target: Figure3D, text: String, color: Color, size: int) -> void:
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
	l.position = _screen(target.global_position + Vector3.UP * 2.25) - Vector2(200, size)
	l.scale = Vector2(1.5, 1.5)
	_overlay.add_child(l)
	var t := create_tween()
	t.tween_property(l, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(0.45)
	t.set_parallel(true)
	t.tween_property(l, "position:y", l.position.y - 30.0, 0.4)
	t.tween_property(l, "modulate:a", 0.0, 0.4)
	t.finished.connect(l.queue_free)

## A spray of sparks where a blow lands
func _sparks(at: Vector3, heavy: bool) -> void:
	var p := CPUParticles3D.new()
	var dot := QuadMesh.new()          # a glowing round spark facing the camera
	dot.size = Vector2.ONE * 0.1
	var m := HealScene3D._glow_mat(Color(1.0, 0.82, 0.45), HealScene3D._glow_texture())
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dot.material = m
	p.mesh = dot
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.2))
	p.scale_amount_curve = shrink
	p.amount = 28 if heavy else 14
	p.lifetime = 0.35
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3(0, 1, 0)
	p.spread = 80.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0 if heavy else 2.8
	p.gravity = Vector3(0, -9.0, 0)
	p.position = at
	_view.add_child(p)
	p.emitting = true
	get_tree().create_timer(0.8).timeout.connect(p.queue_free)

func _shake(amount: float) -> void:
	var t := create_tween()
	for i in 5:
		var k := amount * (1.0 - i / 5.0)
		t.tween_property(_cam, "h_offset", randf_range(-k, k), 0.03)
		t.parallel().tween_property(_cam, "v_offset", randf_range(-k, k) * 0.6, 0.03)
	t.tween_property(_cam, "h_offset", 0.0, 0.04)
	t.parallel().tween_property(_cam, "v_offset", 0.0, 0.04)

func _tween(obj: Object, prop: String, to: Variant, secs: float, trans := Tween.TRANS_QUAD, ease := Tween.EASE_IN_OUT) -> Tween:
	var t := create_tween()
	t.tween_property(obj, prop, to, secs).set_trans(trans).set_ease(ease)
	return t

func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout

# --- Building -----------------------------------------------------------------

func _build(f: Dictionary, terrain: int, night_tint) -> void:
	var night: bool = night_tint != null
	var look := "grass"
	match terrain:
		Constants.TerrainType.FOREST: look = "forest"
		Constants.TerrainType.ROAD: look = "road"

	_container = View3D.new()
	_container.hide()
	add_child(_container)
	_view = _container.view

	var stage := Stage3D.build(look, night, night_tint if night else Color.WHITE, _setting)
	_view.add_child(stage.root)
	_sun = stage.sun
	_env = stage.env
	_sun_energy = _sun.light_energy
	_ambient = _env.ambient_light_energy

	_cam = Camera3D.new()
	_cam.fov = CAM_FOV
	_cam.near = 0.1
	_cam.far = 400.0
	_view.add_child(_cam)
	_cam.position = CAM_FROM
	_aim()

	var half: float = HALF[_ranged]
	for side in ["atk", "def"]:
		var u: Unit = _units[side]
		var fig := Figure3D.make(BattleFigure.config_for(u))
		var party := u.is_player_controlled
		_view.add_child(fig)
		fig.setup(BattleFigure.config_for(u), 1.0 if party else -1.0)
		fig.team = u.team_color()
		fig.line(Vector3(-half, 0, 0), Vector3(half, 0, 0))
		fig.home_t = 0.0 if party else 1.0
		fig.t = fig.home_t
		_fighters[side] = fig

	_overlay = Node2D.new()
	add_child(_overlay)
	for side in ["atk", "def"]:
		var u: Unit = _units[side]
		var plate := ClashScene.Plate.new()
		var s: Dictionary = f[side]
		var shows: bool = side == "atk" or f.def.counters
		plate.setup(u, s if shows else {}, ClashScene.PLATE_H)
		plate.position = Vector2(1280 - 24 - plate.size.x, 720 - ClashScene.PLATE_H - 14) if u.is_player_controlled else Vector2(24, 14)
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
