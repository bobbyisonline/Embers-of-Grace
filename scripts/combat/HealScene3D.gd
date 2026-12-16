extends CanvasLayer
class_name HealScene3D

## The close-up of a heal, in 3D: what HealScene shows, on the same stage as a 3D
## clash (Stage3D and Scenery3D), lit warmer. A battle with "clash_3d" uses it.
##
## The healer stands on the party's mark, near, seen from behind; the wounded one on
## the far mark, hunched, facing them. The camera leans in as the staff goes up and
## the orb flares; the staff comes down toward them, light streams across and falls
## on them as a column with a ring opening on the ground, and they straighten as the
## HP fills. The plate (HealScene.HealPlate) leads with the healer and their Grace.
## Enter, Space, Esc or a click speeds it up.

const HALF := 2.0
const CAM_FROM := ClashScene3D.CAM_FROM
const CAM_AT := ClashScene3D.CAM_AT
const LEAN := 0.78                    # how far the camera moves in on the healer (of the way)
const LIGHT := HealScene.LIGHT
const MIST := HealScene.MIST
const HEAL_TEXT := HealScene.HEAL_TEXT

var _view: SubViewport
var _container: View3D
var _cam: Camera3D
var _sun: DirectionalLight3D
var _env: Environment
var _healer: Figure3D
var _patient: Figure3D               # the healer, if they heal themself
var _plate: HealScene.HealPlate
var _overlay: Node2D
var _vignette: ColorRect
var _fade: ColorRect
var _hint: Label
var _setting: Dictionary = {}
var _lean: float = 0.0               # 0 = the opening framing, 1 = leaned in on the healer

static var _glow_tex: Texture2D

## Wash the map into warm light on the pair, show the heal close up, and come back.
## The same call as HealScene.play, plus what the battle's map holds.
static func play(host: Node, camera: Camera2D, healer: Unit, target: Unit, amount: int,
		terrain: int, night_tint = null, setting: Dictionary = {}) -> void:
	var h := HealScene3D.new()
	h.layer = 50
	h._setting = setting
	host.add_child(h)
	await h._run(camera, healer, target, amount, terrain, night_tint)
	h.queue_free()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

# --- Flow ---------------------------------------------------------------------

func _run(camera: Camera2D, healer: Unit, target: Unit, amount: int, terrain: int, night_tint) -> void:
	_build(healer, target, terrain, night_tint)

	var cam_pos := camera.position
	var cam_zoom := camera.zoom
	var mid: Vector2 = (healer.position + target.position) / 2.0 + Vector2.ONE * Constants.GRID_CELL_SIZE / 2.0
	var push := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	push.tween_property(camera, "position", mid, 0.5)
	push.tween_property(camera, "zoom", cam_zoom * 1.8, 0.5)
	push.tween_property(_fade, "modulate:a", 1.0, 0.35).set_delay(0.15)
	await push.finished
	_container.show()
	_vignette.show()
	_hint.show()
	_plate.show()
	_set_lean(-0.15)
	_tween(self, "_lean", 0.0, 0.9, Tween.TRANS_SINE, Tween.EASE_OUT)
	await _tween(_fade, "modulate:a", 0.0, 0.45).finished

	await _wait(0.35)
	await _cast(target.stats.current_hp, amount)
	if not is_inside_tree():
		return
	await _wait(0.7)

	await _tween(_fade, "modulate:a", 1.0, 0.3).finished
	_container.hide()
	_vignette.hide()
	_hint.hide()
	_plate.hide()
	camera.position = cam_pos
	camera.zoom = cam_zoom
	Engine.time_scale = 1.0
	await _tween(_fade, "modulate:a", 0.0, 0.3).finished

func _process(_delta: float) -> void:
	if _cam:
		_set_lean(_lean)

## Place the camera `k` of the way from the opening framing in toward the healer
func _set_lean(k: float) -> void:
	_lean = k
	var focus := _healer.global_position + Vector3(0.6, 1.2, 0) if _healer else CAM_AT
	var at := CAM_AT.lerp(focus, clampf(k, 0.0, 1.0) * 0.6)
	var from := CAM_FROM.lerp(focus + (CAM_FROM - CAM_AT).normalized() * 3.2, k * LEAN)
	_cam.position = from
	_cam.look_at(at, Vector3.UP)
	if _vignette and _vignette.visible:
		var c := _screen(_healer.global_position + Vector3.UP * 1.2) / Vector2(1280, 720)
		(_vignette.material as ShaderMaterial).set_shader_parameter("center", c)

func _cast(hp_before: int, amount: int) -> void:
	var self_heal := _patient == _healer
	var can_raise := _healer.has_anim("raise")
	# The healer steps in and lifts the staff, the camera leaning in; the orb flares
	if not self_heal:
		_healer.loop("run")
		await _tween(_healer, "t", 0.08, 0.25, Tween.TRANS_SINE, Tween.EASE_OUT).finished
		_healer.loop("idle")
	var lean := _tween(self, "_lean", 1.0, 0.9, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	if can_raise:
		await _healer.play("raise", "")
	var flare := _glow_ball(LIGHT, 0.9)
	flare.position = _healer.glow_point()
	var flare_light := OmniLight3D.new()
	flare_light.light_color = LIGHT
	flare_light.light_energy = 0.0
	flare_light.omni_range = 4.0
	flare.add_child(flare_light)
	_view.add_child(flare)
	var follow := func(): flare.position = _healer.glow_point()
	var swell := create_tween().set_parallel(true)
	swell.tween_method(func(k: float): _set_ball(flare, k), 0.0, 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	swell.tween_property(flare_light, "light_energy", 2.5, 0.5)
	_motes(_healer.global_position + Vector3(0, 0.3, 0), Vector3(0.8, 0.2, 0.6), 30, 1.0)
	_plate.spend_grace()
	await _wait(0.6)

	# Then lowers it toward them, the glow riding the staff down, and the light flows across
	if can_raise:
		var ride := create_tween()
		ride.tween_method(func(_k: float): follow.call(), 0.0, 1.0, 0.38)
		await _healer.play("bless", "")
	follow.call()
	var to := _patient.chest() + Vector3(0, 0.2, 0)
	if not self_heal:
		_tween(self, "_lean", 0.35, 0.6, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
		await _stream(flare.position, to, 0.55)

	# It settles on them: a column of light, a ring opening on the ground, and they straighten
	var feet := _patient.global_position
	var column := _column(feet)
	var ring := _ring(feet)
	var light := OmniLight3D.new()
	light.light_color = MIST
	light.light_energy = 0.0
	light.omni_range = 3.5
	light.position = feet + Vector3(0, 1.6, 0.4)
	_view.add_child(light)
	var glow := create_tween().set_parallel(true)
	glow.tween_method(func(a: float): _set_alpha(column, a), 0.0, 0.3, 0.2)
	glow.tween_property(light, "light_energy", 3.0, 0.2)
	glow.tween_method(func(r: float): ring.scale = Vector3(r, 1, r), 0.2, 1.6, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	glow.tween_method(func(a: float): _set_alpha(ring, a), 0.9, 0.0, 0.7).set_delay(0.3)
	glow.chain().tween_interval(0.35)
	glow.chain().set_parallel(true)
	glow.tween_method(func(a: float): _set_alpha(column, a), 0.3, 0.0, 0.6)
	glow.tween_property(light, "light_energy", 0.0, 0.6)
	glow.finished.connect(func():
		column.queue_free()
		ring.queue_free()
		light.queue_free())
	_motes(feet + Vector3(0, 0.2, 0), Vector3(0.6, 0.1, 0.5), 45, 1.1)

	_patient.set_flash(0.7)
	create_tween().tween_method(_patient.set_flash, 0.7, 0.0, 0.6)
	_popup(_patient, "+%d" % amount if amount > 0 else "Full health", HEAL_TEXT)
	_plate.fill_to(hp_before + amount)
	if not self_heal:
		_patient.play("rise")
	await _wait(0.5)
	var dim := create_tween().set_parallel(true)
	dim.tween_method(func(k: float): _set_ball(flare, k), 1.0, 0.0, 0.4)
	dim.tween_property(flare_light, "light_energy", 0.0, 0.4)
	dim.finished.connect(flare.queue_free)
	if lean.is_valid():
		lean.kill()
	_tween(self, "_lean", 0.0, 0.8, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	if can_raise:
		await _healer.play("lower")
	if not self_heal:
		_healer.loop("idle")

func _input(event: InputEvent) -> void:
	var press: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed)
	if press:
		Engine.time_scale = ClashScene.SKIP_SPEED
		_hint.text = "Speeding up…"
	if press or event is InputEventMouse:
		get_viewport().set_input_as_handled()

# --- Light --------------------------------------------------------------------

## A soft additive material: things drawn in it add light and never darken
static func _glow_mat(color: Color, tex: Texture2D = null) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = color
	m.disable_receive_shadows = true
	if tex:
		m.albedo_texture = tex
	return m

## A round soft spot of light, white in the middle
static func _glow_texture() -> Texture2D:
	if _glow_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.25, Color(1, 1, 1, 0.75))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_glow_tex = t
	return _glow_tex

## A billboard of soft light, `size` metres across at full strength
func _glow_ball(color: Color, size: float) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var m := _glow_mat(color, _glow_texture())
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true     # or every ball draws a metre across
	m.no_depth_test = true
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("size", size)
	mi.scale = Vector3.ONE * 0.001
	return mi

func _set_ball(ball: MeshInstance3D, k: float) -> void:
	var s: float = maxf(0.001, k * float(ball.get_meta("size")))
	ball.scale = Vector3.ONE * s
	(ball.material_override as StandardMaterial3D).albedo_color.a = clampf(k, 0.0, 1.0)

func _set_alpha(mi: MeshInstance3D, a: float) -> void:
	(mi.material_override as StandardMaterial3D).albedo_color.a = a

## Sparks of light drifting up from round `at`
func _motes(at: Vector3, extents: Vector3, amount: int, secs: float) -> void:
	var p := CPUParticles3D.new()
	var dot := QuadMesh.new()          # a soft round spark that always faces the camera
	dot.size = Vector2.ONE * 0.11
	var m := _glow_mat(Color(1.0, 0.9, 0.6), _glow_texture())
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dot.material = m
	p.mesh = dot
	p.amount = amount
	p.lifetime = 1.1
	p.one_shot = true
	p.explosiveness = 0.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = extents
	p.direction = Vector3.UP
	p.spread = 15.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.25, Color(1, 1, 1, 1))
	p.color_ramp = fade
	p.position = at
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_view.add_child(p)
	p.emitting = true
	get_tree().create_timer(secs + 1.4).timeout.connect(p.queue_free)

## A ribbon of light arcing from the staff to the one being healed
func _stream(from: Vector3, to: Vector3, secs: float) -> void:
	var ctrl := (from + to) / 2.0 + Vector3(0, 1.1, 0.3)
	var beads: Array = []
	for i in 10:
		var b := _glow_ball(LIGHT if i > 1 else MIST, 0.45 if i == 0 else 0.3)
		_view.add_child(b)
		beads.append(b)
	var run := func(t: float):
		for i in beads.size():
			var k: float = t - i * 0.045
			var b: MeshInstance3D = beads[i]
			if k < 0.0 or k > 1.0:
				b.visible = false
				continue
			b.visible = true
			b.position = from.lerp(ctrl, k).lerp(ctrl.lerp(to, k), k)
			_set_ball(b, (1.0 - i / 12.0) * (1.0 - smoothstep(0.85, 1.0, k) * 0.7))
	var t := create_tween()
	t.tween_method(run, 0.0, 1.45, secs * 1.45)    # the tail runs past the end, so it drains in
	t.finished.connect(func():
		for b in beads:
			b.queue_free())
	await _wait(secs)

## A column of light falling on someone: an open cylinder, fading off upward
func _column(feet: Vector3) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = 0.75
	c.bottom_radius = 0.55
	c.height = 7.0
	c.cap_top = false
	c.cap_bottom = false
	c.radial_segments = 16
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 1))
	g.add_point(0.85, Color(1, 1, 1, 0.9))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	tex.width = 4
	tex.height = 64
	var mi := MeshInstance3D.new()
	mi.mesh = c
	mi.material_override = _glow_mat(Color(MIST, 0.0), tex)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = feet + Vector3(0, 3.5, 0)
	_view.add_child(mi)
	return mi

## A ring of light opening on the ground
func _ring(feet: Vector3) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = 0.42
	t.outer_radius = 0.5
	t.rings = 24
	t.ring_segments = 4
	var mi := MeshInstance3D.new()
	mi.mesh = t
	mi.material_override = _glow_mat(Color(LIGHT, 0.9))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = feet + Vector3(0, 0.03, 0)
	mi.scale = Vector3(0.2, 1, 0.2)
	_view.add_child(mi)
	return mi

## Slanting shafts of warm light from above, behind the pair, slowly breathing:
## long soft-edged quads, never reaching the ground
func _shafts() -> void:
	for i in 4:
		var q := QuadMesh.new()
		q.size = Vector2(1.1 + i * 0.4, 11.0)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		var m := _glow_mat(Color(LIGHT, 0.0), _glow_texture())
		m.disable_fog = true
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(-3.0 + i * 2.1, 6.0, -3.5 - i * 0.8)
		mi.rotation = Vector3(0, 0.6, -0.4)
		_view.add_child(mi)
		var lo := 0.08
		var hi := 0.2
		var breathe := create_tween().set_loops()
		breathe.tween_method(func(a: float): _set_alpha(mi, a), lo, hi, 1.6 + i * 0.4).set_trans(Tween.TRANS_SINE)
		breathe.tween_method(func(a: float): _set_alpha(mi, a), hi, lo, 1.6 + i * 0.4).set_trans(Tween.TRANS_SINE)

# --- Text ---------------------------------------------------------------------

func _screen(p: Vector3) -> Vector2:
	return _container.to_canvas(_cam.unproject_position(p))

func _popup(target: Figure3D, text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Fonts.serif())
	l.add_theme_font_size_override("font_size", 50)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.12, 0.06))
	l.add_theme_constant_override("outline_size", 12)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size = Vector2(400, 70)
	l.pivot_offset = l.size / 2.0
	l.position = _screen(target.global_position + Vector3.UP * 2.3) - Vector2(200, 60)
	l.modulate.a = 0.0
	_overlay.add_child(l)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(l, "modulate:a", 1.0, 0.25)
	t.tween_property(l, "position:y", l.position.y - 40.0, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.chain().tween_property(l, "modulate:a", 0.0, 0.4)
	t.finished.connect(l.queue_free)

func _tween(obj: Object, prop: String, to: Variant, secs: float, trans := Tween.TRANS_QUAD, ease := Tween.EASE_IN_OUT) -> Tween:
	var t := create_tween()
	t.tween_property(obj, prop, to, secs).set_trans(trans).set_ease(ease)
	return t

func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout

# --- Building -----------------------------------------------------------------

func _build(healer: Unit, target: Unit, terrain: int, night_tint) -> void:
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
	# Warmer than a fight: a golden sun, or by night the moon with a warm cast
	if night:
		_sun.light_color = (night_tint as Color).lightened(0.25).lerp(Color(1.0, 0.85, 0.6), 0.3)
		_env.ambient_light_color = (night_tint as Color).lerp(Color(1.0, 0.85, 0.6), 0.25)
	else:
		_sun.light_color = Color(1.0, 0.84, 0.6)
		_sun.light_energy *= 1.1
		_env.fog_light_color = (_env.fog_light_color as Color).lerp(Color(1.0, 0.85, 0.6), 0.4)
	_env.glow_intensity = 0.75

	_cam = Camera3D.new()
	_cam.fov = ClashScene3D.CAM_FOV
	_cam.near = 0.1
	_cam.far = 400.0
	_view.add_child(_cam)

	_healer = Figure3D.make(BattleFigure.config_for(healer))
	_view.add_child(_healer)
	_healer.setup(BattleFigure.config_for(healer), 1.0)
	_healer.team = healer.team_color()
	if healer == target:
		_healer.line(Vector3.ZERO, Vector3.ZERO)
		_patient = _healer
	else:
		_healer.line(Vector3(-HALF, 0, 0), Vector3(HALF, 0, 0))
		_patient = Figure3D.make(BattleFigure.config_for(target))
		_view.add_child(_patient)
		_patient.setup(BattleFigure.config_for(target), -1.0)
		_patient.team = target.team_color()
		_patient.line(Vector3(-HALF, 0, 0), Vector3(HALF, 0, 0))
		_patient.home_t = 1.0
		_patient.t = 1.0
		_patient.loop("hurt")
	_healer.home_t = 0.0
	_healer.t = 0.0
	_shafts()
	_set_lean(0.0)

	# Darker edges, warmer middle (HealScene's vignette, over the scaled-up scene)
	_vignette = ColorRect.new()
	_vignette.size = Vector2(1280, 720)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.material = HealScene._vignette_material()
	_vignette.hide()
	add_child(_vignette)

	_overlay = Node2D.new()
	add_child(_overlay)

	_plate = HealScene.HealPlate.new()
	_plate.setup(healer, target)
	_plate.position = Vector2(1280 - 24 - _plate.size.x, 720 - _plate.size.y - 14)
	_plate.hide()
	add_child(_plate)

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

	_fade = ColorRect.new()
	_fade.color = MIST
	_fade.size = Vector2(1280, 720)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.modulate.a = 0.0
	add_child(_fade)
