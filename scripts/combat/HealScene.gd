extends CanvasLayer
class_name HealScene

## The close-up of a heal: quieter and warmer than a clash, and about the healer. The
## map dissolves into warm light instead of cutting to black. The healer is in the
## foreground, lower left, in the light, seen three-quarter from behind as the party is
## in a clash; the one being healed stands further off, hunched, facing them. The camera
## leans in on the healer as the staff goes up; then it comes down toward the wounded
## one, light flows across and settles on them as a column and a ring, and they
## straighten as the HP fills. The plate leads with the healer and their Grace (pips).
##
## Same art and figures as ClashScene (BattleFigure, the terrain backdrop), lit and
## framed differently. Press Enter, Space, Esc or click to speed it up.

const PX := ClashScene.PX
const HEALER := Vector2(400, 640)     # feet, in the foreground
const PATIENT := Vector2(890, 480)    # feet, further off, facing the healer
const PATIENT_SCALE := 0.74
const PUSH := 1.07                    # how far the camera leans in on the healer
const SHADE := Color(0.86, 0.84, 0.86)  # the far figure, a little out of the light
const LIGHT := Color(1.0, 0.86, 0.5)
const MIST := Color(1.0, 0.96, 0.84)
const HEAL_TEXT := Color(0.72, 1.0, 0.62)

var _world: Node2D
var _healer: ClashScene.Fighter
var _patient: ClashScene.Fighter      # the healer, if they heal themself
var _plate: HealPlate
var _fade: ColorRect
var _hint: Label
var _night_tint: Color = Color.WHITE

static var _vignette_shader: Shader

## Fade the map into warm light on the pair, show the heal close up, and come back.
## `amount` is the HP actually restored.
static func play(host: Node, camera: Camera2D, healer: Unit, target: Unit, amount: int,
		terrain: int, night_tint = null) -> void:
	var h := HealScene.new()
	h.layer = 50
	host.add_child(h)
	await h._run(camera, healer, target, amount, terrain, night_tint)
	h.queue_free()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

# --- Flow ------------------------------------------------------------------

func _run(camera: Camera2D, healer: Unit, target: Unit, amount: int, terrain: int, night_tint) -> void:
	if night_tint != null:
		_night_tint = night_tint
	_build(healer, target, terrain, night_tint != null)

	# Into the light: the camera drifts in on the pair as the screen washes warm
	var cam_pos := camera.position
	var cam_zoom := camera.zoom
	var mid: Vector2 = (healer.position + target.position) / 2.0 + Vector2.ONE * Constants.GRID_CELL_SIZE / 2.0
	var push := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	push.tween_property(camera, "position", mid, 0.5)
	push.tween_property(camera, "zoom", cam_zoom * 1.8, 0.5)
	push.tween_property(_fade, "modulate:a", 1.0, 0.35).set_delay(0.15)
	await push.finished
	_world.show()
	_hint.show()
	_plate.show()
	await _tween(_fade, "modulate:a", 0.0, 0.45).finished

	await _wait(0.35)
	await _cast(target.stats.current_hp, amount)
	if not is_inside_tree():
		return
	await _wait(0.7)

	# And back
	await _tween(_fade, "modulate:a", 1.0, 0.3).finished
	_world.hide()
	_hint.hide()
	_plate.hide()
	camera.position = cam_pos
	camera.zoom = cam_zoom
	Engine.time_scale = 1.0
	await _tween(_fade, "modulate:a", 0.0, 0.3).finished

func _cast(hp_before: int, amount: int) -> void:
	var self_heal := _patient == _healer
	# The healer steps in and lifts the staff; the orb gathers light
	if not self_heal:
		_healer.loop("run")
		await _tween(_healer, "t", 0.08, 0.25, Tween.TRANS_SINE, Tween.EASE_OUT).finished
	var lean := _lean_in(PUSH, 0.9)
	await _healer.play("raise", "")
	var orb := _glow_at("raise")
	var flare := Glow.new()
	flare.position = orb
	flare.radius = 30.0 * _healer.scale.x
	flare.color = LIGHT
	flare.modulate.a = 0.0
	_world.add_child(flare)
	var swell := create_tween().set_parallel(true)
	swell.tween_property(flare, "modulate:a", 1.0, 0.25)
	swell.tween_property(flare, "radius", 70.0 * _healer.scale.x, 0.6).set_trans(Tween.TRANS_SINE)
	var motes := Motes.new()
	_world.add_child(motes)
	motes.emit(Rect2(_healer.position + Vector2(-90, -40) * _healer.scale.x, Vector2(180, 30) * _healer.scale.x), 26.0, 0.8, Vector2(0, -120))
	_plate.spend_grace()
	await _wait(0.6)

	# Then lowers it toward them, the glow riding the staff down, and the light flows across
	var from := _glow_at("bless")
	_tween(flare, "position", from, 0.1, Tween.TRANS_SINE, Tween.EASE_OUT)
	_tween(flare, "radius", 46.0 * _healer.scale.x, 0.1)
	await _healer.play("bless", "")
	var to := _patient.position + Vector2(0, -170) * _patient.scale.x
	if not self_heal:
		var stream := Stream.new()
		_world.add_child(stream)
		await stream.flow(from, to, LIGHT, 0.5)

	# It settles on them: a column of light, a ring on the ground, and they straighten
	var column := Column.new()
	column.position = _patient.position
	column.width = 130.0 * _patient.scale.x
	column.color = MIST
	_world.add_child(column)
	_world.move_child(column, _patient.get_index())
	var ring := Ring.new()
	ring.position = _patient.position
	ring.color = LIGHT
	_world.add_child(ring)
	_world.move_child(ring, _patient.get_index())
	column.modulate.a = 0.0
	var light := create_tween()
	light.tween_property(column, "modulate:a", 1.0, 0.2)
	light.tween_interval(0.5)
	light.tween_property(column, "modulate:a", 0.0, 0.6)
	light.finished.connect(column.queue_free)
	var grow := create_tween().set_parallel(true)
	grow.tween_property(ring, "radius", 120.0 * _patient.scale.x, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	grow.tween_property(ring, "modulate:a", 0.0, 0.9).set_delay(0.3)
	grow.finished.connect(ring.queue_free)
	motes.emit(Rect2(_patient.position + Vector2(-70, -20) * _patient.scale.x, Vector2(140, 20) * _patient.scale.x), 40.0, 0.9, Vector2(0, -160))

	_patient.set_flash(0.7)
	create_tween().tween_method(_patient.set_flash, 0.7, 0.0, 0.6)
	_popup(_patient, "+%d" % amount if amount > 0 else "Full health", HEAL_TEXT)
	_plate.fill_to(hp_before + amount)
	if not self_heal:
		_patient.play("rise")
	await _wait(0.5)
	_tween(flare, "modulate:a", 0.0, 0.4)
	if lean:
		lean.kill()
	_lean_in(1.0, 0.8)
	await _healer.play("lower")
	if not self_heal:
		_healer.loop("idle")

## Lean the camera in on the healer (scale the world about their chest)
func _lean_in(to: float, secs: float) -> Tween:
	var c := _healer.position + Vector2(0, -150) * _healer.scale.x
	var t := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(_world, "scale", Vector2(to, to), secs)
	t.tween_property(_world, "position", c * (1.0 - to), secs)
	return t

## Where the staff's glow is on screen, at the end of one of the healer's animations
func _glow_at(anim: String) -> Vector2:
	var p = BattleFigure.glow_point(_healer.cfg, anim, _healer.view)
	if p == null:
		return _healer.position + Vector2(0, -260) * _healer.scale.x
	var art: Vector2 = p
	if _healer.sprite.flip_h:
		art.x = -art.x
	return _healer.position + art * PX * _healer.scale.x

func _input(event: InputEvent) -> void:
	var press: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventMouseButton and event.pressed)
	if press:
		Engine.time_scale = ClashScene.SKIP_SPEED
		_hint.text = "Speeding up…"
	if press or event is InputEventMouse:
		get_viewport().set_input_as_handled()

func _popup(target: Node2D, text: String, color: Color) -> void:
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
	l.position = target.position + Vector2(-200, -380 * target.scale.x)
	l.modulate.a = 0.0
	_world.add_child(l)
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

# --- Building --------------------------------------------------------------

func _build(healer: Unit, target: Unit, terrain: int, night: bool) -> void:
	_world = Node2D.new()
	_world.hide()
	add_child(_world)

	# The same landscape as a clash, washed warm (by night, moonlit with a warm cast)
	var back := Sprite2D.new()
	back.texture = ClashScene._backdrop(terrain, night)
	back.centered = false
	back.scale = Vector2(PX, PX)
	back.position = Vector2(-(ClashScene.ART.x * PX - 1280) / 2.0, 0)
	back.modulate = _night_tint.lerp(Color(1.0, 0.85, 0.6), 0.3) if night else Color(1.06, 0.96, 0.8)
	_world.add_child(back)
	var shafts := Shafts.new()
	shafts.color = LIGHT
	_world.add_child(shafts)

	var tint := Color.WHITE.lerp(_night_tint, 0.3) if night else Color(1.04, 1.0, 0.94)
	_healer = ClashScene.Fighter.new()
	_healer.setup(BattleFigure.config_for(healer), 1, 1.0, tint, ClashScene._flash_material())
	_healer.home_t = 0.0
	if healer == target:
		_healer.line(Vector2(560, 600), Vector2(560, 600), 1.0, 1.0)
		_patient = _healer
	else:
		_patient = ClashScene.Fighter.new()
		_patient.setup(BattleFigure.config_for(target), -1, -1.0, tint * SHADE, ClashScene._flash_material())
		_patient.line(HEALER, PATIENT, 500.0, PATIENT_SCALE)
		_patient.home_t = 1.0
		_patient.t = 1.0
		_patient.loop("hurt")
		_world.add_child(_patient)    # further off, so drawn first
		_healer.line(HEALER, PATIENT, 500.0, PATIENT_SCALE)
	_healer.t = _healer.home_t
	_world.add_child(_healer)

	# Darker edges, warmer middle
	var vignette := ColorRect.new()
	vignette.size = Vector2(1280, 720)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.material = _vignette_material()
	var focus := _healer.position + Vector2(0, -150) * _healer.scale.x
	(vignette.material as ShaderMaterial).set_shader_parameter("center", focus / Vector2(1280, 720))
	_world.add_child(vignette)

	_plate = HealPlate.new()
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

static func _vignette_material() -> ShaderMaterial:
	if _vignette_shader == null:
		_vignette_shader = Shader.new()
		_vignette_shader.code = """
shader_type canvas_item;
uniform vec2 center = vec2(0.5, 0.55);
void fragment() {
	vec2 d = (UV - center) * vec2(1.0, 0.7);
	float r = length(d);
	vec3 warm = vec3(1.0, 0.82, 0.45);
	float edge = smoothstep(0.24, 0.7, r);
	float glow = (1.0 - smoothstep(0.0, 0.26, r)) * 0.14;
	COLOR = vec4(mix(warm, vec3(0.06, 0.03, 0.02), edge), max(edge * 0.55, glow));
}
"""
	var m := ShaderMaterial.new()
	m.shader = _vignette_shader
	return m

static func _additive() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return m

# --- Pieces ----------------------------------------------------------------

## The plate: the healer, their staff and Grace (as pips) first; then who they heal,
## with the HP filling
class HealPlate extends PanelContainer:
	var _hp_label: Label
	var _bar: ClashScene.HpBar
	var _pips: Pips

	func setup(healer: Unit, target: Unit) -> void:
		add_theme_stylebox_override("panel", PaperArt.vellum(22))
		theme = MenuStyle.theme()
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(560, 140)
		size = custom_minimum_size
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 4)
		add_child(box)

		# The healer
		var top := HBoxContainer.new()
		box.add_child(top)
		var name_l := MenuStyle.label(healer.stats.unit_name, 26, Unit.PARTY_COLOR.darkened(0.45))
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(name_l)
		var staff := Label.new()
		staff.text = healer.stats.weapon_name
		staff.add_theme_font_override("font", Fonts.serif_italic())
		staff.add_theme_font_size_override("font_size", 18)
		staff.add_theme_color_override("font_color", MenuStyle.MUTED)
		top.add_child(staff)

		var grace_row := HBoxContainer.new()
		grace_row.add_theme_constant_override("separation", 12)
		box.add_child(grace_row)
		grace_row.add_child(MenuStyle.label("Grace", 16, MenuStyle.MUTED))
		_pips = Pips.new()
		_pips.setup(healer.stats.grace_points, healer.stats.max_grace_points)
		_pips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grace_row.add_child(_pips)

		# Who they heal
		var hp_row := HBoxContainer.new()
		hp_row.add_theme_constant_override("separation", 10)
		box.add_child(hp_row)
		var who := Label.new()
		who.text = "Healing %s" % target.stats.unit_name if healer != target else "Healing"
		who.add_theme_font_override("font", Fonts.serif_italic())
		who.add_theme_font_size_override("font_size", 17)
		who.add_theme_color_override("font_color", MenuStyle.INK)
		hp_row.add_child(who)
		hp_row.add_child(MenuStyle.label("HP", 15, MenuStyle.MUTED))
		_hp_label = MenuStyle.label(str(target.stats.current_hp), 22)
		_hp_label.custom_minimum_size.x = 34
		hp_row.add_child(_hp_label)
		_bar = ClashScene.HpBar.new()
		_bar.setup(target.stats.max_hp, target.stats.current_hp, Color("#6fbf5a"))
		_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hp_row.add_child(_bar)

	func spend_grace() -> void:
		_pips.spend(Constants.GRACE_COST_HEAL)

	func fill_to(hp: int) -> void:
		_hp_label.text = str(hp)
		_bar.fill_to(hp)

## Grace as a row of small lit candles-flames: dark when spent
class Pips extends Control:
	var have: int = 0
	var most: int = 1
	var _spent: int = 0
	var _fade: float = 1.0

	func setup(h: int, m: int) -> void:
		have = h
		most = max(1, m)
		custom_minimum_size = Vector2(most * 22, 20)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func spend(n: int) -> void:
		_spent = n
		create_tween().tween_method(_set_fade, 1.0, 0.0, 0.6)

	func _set_fade(v: float) -> void:
		_fade = v
		queue_redraw()

	func _draw() -> void:
		for i in most:
			var c := Vector2(10 + i * 22, 10)
			var lit := i < have - _spent
			var going := not lit and i < have
			draw_circle(c, 7.0, Color(0.16, 0.11, 0.08))
			if lit or going:
				var a := 1.0 if lit else _fade
				draw_circle(c, 5.0, Color(1.0, 0.78, 0.35, a))
				draw_circle(c + Vector2(-1, -1), 2.2, Color(1.0, 0.97, 0.8, a))

## A soft round glow
class Glow extends Node2D:
	var color: Color = Color.WHITE
	var radius: float = 40.0:
		set(v):
			radius = v
			queue_redraw()

	func _ready() -> void:
		material = HealScene._additive()

	func _draw() -> void:
		for i in 6:
			var k := 1.0 - i / 6.0
			draw_circle(Vector2.ZERO, radius * k, Color(color, 0.09 + 0.05 * i))

## Sparks of light drifting up, drawn as art-sized squares
class Motes extends Node2D:
	var _motes: Array = []       # [pos, vel, life, max_life]
	var _sources: Array = []     # {area, rate, left, drift, owed}

	func _ready() -> void:
		material = HealScene._additive()

	## Release about `rate` motes a second over `secs`, from `area`, drifting by `drift`
	func emit(area: Rect2, rate: float, secs: float, drift: Vector2) -> void:
		_sources.append({"area": area, "rate": rate, "left": secs, "drift": drift, "owed": 0.0})

	func _process(delta: float) -> void:
		for src in _sources:
			src.left -= delta
			src.owed += src.rate * delta
			while src.owed >= 1.0:
				src.owed -= 1.0
				var area: Rect2 = src.area
				var p := area.position + Vector2(randf() * area.size.x, randf() * area.size.y)
				var life := randf_range(0.7, 1.3)
				_motes.append([p, src.drift * randf_range(0.6, 1.2) + Vector2(randf_range(-20, 20), 0), life, life])
		_sources = _sources.filter(func(src): return src.left > 0.0)
		for m in _motes:
			m[0] += m[1] * delta
			m[0].x += sin(m[2] * 6.0 + m[0].y * 0.02) * 0.6
			m[2] -= delta
		_motes = _motes.filter(func(m): return m[2] > 0.0)
		queue_redraw()

	func _draw() -> void:
		for m in _motes:
			var a: float = sin(PI * m[2] / m[3])
			var p: Vector2 = (m[0] / ClashScene.PX).floor() * ClashScene.PX
			draw_rect(Rect2(p, Vector2.ONE * ClashScene.PX), Color(1.0, 0.88, 0.55, a))
			if m[3] > 1.1:
				draw_rect(Rect2(p - Vector2.ONE * ClashScene.PX, Vector2.ONE * ClashScene.PX * 3), Color(1.0, 0.8, 0.4, a * 0.25))

## A ribbon of light arcing from the staff to the one being healed
class Stream extends Node2D:
	var _from: Vector2
	var _to: Vector2
	var _color: Color
	var _t: float = 0.0

	func _ready() -> void:
		material = HealScene._additive()

	func flow(from: Vector2, to: Vector2, color: Color, secs: float) -> void:
		_from = from
		_to = to
		_color = color
		var t := create_tween()
		t.tween_property(self, "_t", 1.4, secs * 1.4)
		t.finished.connect(queue_free)
		await get_tree().create_timer(secs).timeout

	func _point(k: float) -> Vector2:
		var ctrl := (_from + _to) / 2.0 + Vector2(0, -120)
		return _from.lerp(ctrl, k).lerp(ctrl.lerp(_to, k), k)

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var px := ClashScene.PX
		for i in 28:
			var k := _t - i * 0.016
			if k < 0.0 or k > 1.0:
				continue
			var p := (_point(k) / px).floor() * px
			var a := 1.0 - i / 28.0
			var size := px * (2 if i < 4 else 1)
			draw_rect(Rect2(p - Vector2.ONE * size / 2.0, Vector2.ONE * size), Color(1.0, 0.97, 0.85, a))
			draw_rect(Rect2(p - Vector2.ONE * px * 2, Vector2.ONE * px * 4), Color(_color, a * 0.2))

## A column of light falling on someone
class Column extends Node2D:
	var width: float = 120.0
	var color: Color = Color.WHITE

	func _ready() -> void:
		material = HealScene._additive()

	func _draw() -> void:
		var bands := 8
		for i in bands:
			var w := width * (1.0 - i / float(bands))
			draw_rect(Rect2(-w / 2.0, -720, w, 720 + 8), Color(color, 0.05 + 0.02 * i))

## A ring of light opening on the ground, drawn flat in perspective
class Ring extends Node2D:
	var color: Color = Color.WHITE
	var radius: float = 10.0:
		set(v):
			radius = v
			queue_redraw()

	func _ready() -> void:
		material = HealScene._additive()

	func _draw() -> void:
		draw_set_transform(Vector2(0, -4), 0.0, Vector2(1.0, 0.3))
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(color, 0.9), 6.0)
		draw_arc(Vector2.ZERO, radius * 0.7, 0.0, TAU, 40, Color(color, 0.45), 3.0)

## Slanting shafts of light from above, slowly breathing
class Shafts extends Node2D:
	var color: Color = Color.WHITE
	var _t: float = 0.0

	func _ready() -> void:
		material = HealScene._additive()

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		for i in 3:
			var x := 380.0 + i * 230.0
			var a := 0.05 + 0.03 * sin(_t * 1.3 + i * 2.1)
			var w := 70.0 + i * 25.0
			draw_colored_polygon(PackedVector2Array([Vector2(x, -10), Vector2(x + w, -10),
				Vector2(x + w + 260, 720), Vector2(x + 200, 720)]), Color(color, a))
