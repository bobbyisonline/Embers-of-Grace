extends CanvasLayer
class_name BattleView3D

## The battle map in 3D (2.5D): a battle uses it when its JSON has "map_3d": true.
##
## The battle itself still runs on the 2D grid: GridManager, the units, their moves,
## tweens and animations are untouched and simply hidden. This view mirrors them
## every frame:
##   the map is Map3D, built from the battle's rows in the clash scenes' style;
##   each unit is its live 2D sprite frame on an upright Sprite3D, so walking, facing,
##   lunges, hit flashes and fades all come through as they are;
##   highlights, enemy reach, goal tiles and the selection are tinted tiles on the
##   ground; HP bars and floating text are drawn over the top;
##   the camera follows the 2D camera (panning, and the push-in before a clash);
##   the mouse is cast into the scene and raises the same EventBus cell_hovered and
##   cell_clicked a 2D cell would.
## Tall things (houses, trees) fade when a unit or the cursor is behind them.
##
## Rendered at half the screen's size with hard edges, so a sprite pixel stays one
## screen pixel pair, as on the 2D map. 2D world pixel p maps to (p.x, p.y) / 64 on the
## ground: one grid cell is one metre.

const CELL := float(Constants.GRID_CELL_SIZE)
const PITCH := 40.0              # degrees the camera looks down
const FOV := 20.0              # narrow, so the back rows aren't shrunk much by distance
const FADED := 0.32              # opacity of a house or tree in the way
const FADE_SPEED := 4.0          # opacity a second it fades in or out by

var battle: Node                 # BattleController
var grid: GridManager
var cam2d: Camera2D
var _view: SubViewport
var _container: View3D
var _cam: Camera3D
var _world: Node3D
var _overlay: Overlay
var _mirrors: Dictionary = {}    # Unit -> UnitMirror
var _tiles: Dictionary = {}      # Vector2i -> MeshInstance3D (highlights)
var _threat_tiles: Dictionary = {}
var _threat_key := ""
var _threat_lines: MeshInstance3D
var _goal: Array = []
var _cursor: MeshInstance3D
var _hovered := Vector2i(-1, -1)
var _occluders: Array = []
var _night: bool = false
var _tint: Color = Color.WHITE

var _ring_tex: ImageTexture

## Set up over `controller`'s battle: call after the grid is built and the camera framed
static func attach(controller: Node) -> BattleView3D:
	var v := BattleView3D.new()
	v.layer = 0
	v.battle = controller
	v.grid = controller.grid_manager
	v.cam2d = controller.camera
	controller.add_child(v)
	v._build()
	return v

func _build() -> void:
	var cfg: Dictionary = battle.config
	_night = cfg.has("tint")
	_tint = Color(cfg.tint) if _night else Color.WHITE

	# The 2D world stays running underneath, unseen and unclickable
	grid.visible = false
	var bg := battle.get_node_or_null("Background")
	if bg:
		bg.visible = false
	for cell in grid.grid.values():
		var area: Area2D = cell.get_node_or_null("InputArea")
		if area:
			area.input_pickable = false

	_container = View3D.new()
	add_child(_container)
	_view = _container.view
	_world = Node3D.new()
	_view.add_child(_world)

	AreaView3D.settle()          # an area being built ahead shares Map3D's caches
	var built := Map3D.build(cfg.get("map", []), _night)
	_world.add_child(built.root)
	_occluders = built.occluders
	_light(built.doors)

	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.near = 0.5
	_cam.far = 300.0
	_world.add_child(_cam)

	# Ground tiles for highlights and reach, the cursor, the goal
	for pos in grid.grid:
		_tiles[pos] = _tile(pos, 0.012, 0.94)
		_threat_tiles[pos] = _tile(pos, 0.008, 1.0)
	_threat_lines = MeshInstance3D.new()
	_threat_lines.mesh = ImmediateMesh.new()
	_threat_lines.material_override = _unlit(Color.WHITE, true)
	(_threat_lines.material_override as StandardMaterial3D).vertex_color_use_as_albedo = true
	_world.add_child(_threat_lines)
	for c in cfg.get("goal", {}).get("cells", []):
		var t := _tile(Vector2i(c[0], c[1]), 0.01, 0.86)
		t.visible = true
		(t.material_override as StandardMaterial3D).albedo_color = Color(1.0, 0.78, 0.3, 0.55)
		_goal.append(t)
	_cursor = _outline_tile()
	_world.add_child(_cursor)

	_overlay = Overlay.new()
	_overlay.view = self
	add_child(_overlay)
	_sync_camera()

func _light(doors: Array) -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.03
	# Shade in the creases and where things meet the ground, as in the clash scenes
	env.ssao_enabled = true
	env.ssao_radius = 0.45
	env.ssao_intensity = 1.5
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.shadow_blur = 0.35           # the shadow map is 8192 now (project settings): keep its edge
	if _night:
		sky_mat.sky_top_color = Color("#06080f")
		sky_mat.sky_horizon_color = Color("#232b4c")
		sky_mat.ground_horizon_color = Color("#141a2c")
		sky_mat.ground_bottom_color = Color("#06080a")
		env.ambient_light_color = _tint
		env.ambient_light_sky_contribution = 0.3
		env.ambient_light_energy = 0.55
		env.fog_light_color = Color("#141a30")
		env.fog_density = 0.03
		env.tonemap_exposure = 1.3
		sun.light_color = _tint.lightened(0.3)
		sun.light_energy = 0.45
		# Lamplight in the doorways
		for d in doors:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.7, 0.4)
			l.light_energy = 1.1
			l.omni_range = 2.6
			l.position = d
			_world.add_child(l)
	else:
		sky_mat.sky_top_color = Color("#5f7fa0")
		sky_mat.sky_horizon_color = Color("#d6c69c")
		sky_mat.ground_horizon_color = Color("#a8a87a")
		env.ambient_light_energy = 0.5
		env.ambient_light_sky_contribution = 0.6
		env.fog_light_color = Color("#b8b8a0")
		env.fog_density = 0.0035
		env.tonemap_exposure = 0.95
		sun.light_color = Color(1.0, 0.9, 0.75)    # the clash scenes' warm afternoon sun
		sun.light_energy = 1.4
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	_world.add_child(sun)
	# From the upper left, in front: lit faces toward the camera, shadows fall back and right
	sun.look_at_from_position(Vector3(-6, 10, 12), Vector3(2, 0, 0))

# --- Every frame ----------------------------------------------------------------

func _process(_delta: float) -> void:
	_sync_camera()
	_sync_units()
	_sync_tiles()
	_sync_threats()
	_update_hover()
	_sync_occluders()
	var pulse := 0.75 + 0.25 * sin(Time.get_ticks_msec() / 260.0)
	for g in _goal:
		g.transparency = 1.0 - pulse
	_overlay.queue_redraw()

## The 3D camera looks at what the 2D camera centres on, from as far as its zoom says
func _sync_camera() -> void:
	# A little north of it: roofs and trees stand up off the back rows
	var target := Vector3(cam2d.position.x / CELL, 0, cam2d.position.y / CELL - 0.5)
	# Far enough to fit the cells the 2D camera shows top to bottom on the tilted
	# ground, plus a little: at this low angle the sides would crop otherwise
	var vis_h := 720.0 / cam2d.zoom.y / CELL
	var p := deg_to_rad(PITCH)
	var d := 1.18 * vis_h * sin(p) / (2.0 * tan(deg_to_rad(FOV) / 2.0))
	_cam.position = target + Vector3(0, sin(p), cos(p)) * d
	_cam.look_at(target, Vector3.UP)

func _sync_units() -> void:
	for child in grid.get_children():
		if child is Unit and not _mirrors.has(child):
			var m := UnitMirror.new()
			_world.add_child(m)
			m.setup(child, _night, ring_texture())
			_mirrors[child] = m
	for u in _mirrors.keys():
		if not is_instance_valid(u):
			_mirrors[u].queue_free()
			_mirrors.erase(u)
		else:
			_mirrors[u].sync()

func _sync_tiles() -> void:
	for pos in _tiles:
		var cell: GridCell = grid.get_cell(pos)
		var t: MeshInstance3D = _tiles[pos]
		var on: bool = cell != null and cell.is_highlighted
		t.visible = on
		if on:
			(t.material_override as StandardMaterial3D).albedo_color = cell.highlight_color

## Enemy reach: the ThreatOverlay's cells, tinted, with their edges drawn
func _sync_threats() -> void:
	var t: ThreatOverlay = battle.threats
	if t == null:
		return
	var zone: Dictionary = t._zone
	var focus: Dictionary = t._focus
	var key := "%d|%d" % [zone.hash(), focus.hash()]
	if key == _threat_key:
		return
	_threat_key = key
	for pos in _threat_tiles:
		var tile: MeshInstance3D = _threat_tiles[pos]
		tile.visible = zone.has(pos) or focus.has(pos)
		if tile.visible:
			(tile.material_override as StandardMaterial3D).albedo_color = \
				ThreatOverlay.FOCUS_COLOR if focus.has(pos) else ThreatOverlay.ZONE_COLOR
	var im: ImmediateMesh = _threat_lines.mesh
	im.clear_surfaces()
	if zone.is_empty() and focus.is_empty():
		return
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	_edges(im, zone, ThreatOverlay.ZONE_EDGE)
	_edges(im, focus, ThreatOverlay.EDGE_COLOR)
	im.surface_end()

func _edges(im: ImmediateMesh, cells: Dictionary, color: Color) -> void:
	const Y := 0.02
	for c in cells:
		var x := float(c.x)
		var z := float(c.y)
		var sides := [
			[Vector2i.UP, Vector3(x, Y, z), Vector3(x + 1, Y, z)],
			[Vector2i.DOWN, Vector3(x, Y, z + 1), Vector3(x + 1, Y, z + 1)],
			[Vector2i.LEFT, Vector3(x, Y, z), Vector3(x, Y, z + 1)],
			[Vector2i.RIGHT, Vector3(x + 1, Y, z), Vector3(x + 1, Y, z + 1)],
		]
		for s in sides:
			if not cells.has(c + s[0]):
				im.surface_set_color(color)
				im.surface_add_vertex(s[1])
				im.surface_set_color(color)
				im.surface_add_vertex(s[2])

## Fade houses and trees that stand in front of a unit or the cursor, easing in and
## out rather than snapping, so sweeping the mouse past them doesn't make them blink
func _sync_occluders() -> void:
	var behind: Array = [_hovered]
	for u in _mirrors:
		if is_instance_valid(u):
			behind.append(u.grid_position)
	var step := get_process_delta_time() * FADE_SPEED
	for o in _occluders:
		var rect: Rect2i = o.rect
		var hides := false
		for p in behind:
			if rect.has_point(p):
				hides = true
				break
		var node: Node = o.node
		var now: float = node.get_meta("alpha", 1.0)
		_fade(node, move_toward(now, FADED if hides else 1.0, step))

func _fade(node: Node, a: float) -> void:
	if node.has_meta("alpha") and is_equal_approx(node.get_meta("alpha"), a):
		return
	if a > 0.995:
		a = 1.0
	node.set_meta("alpha", a)
	if node is Sprite3D:
		var s := node as Sprite3D
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD if a >= 1.0 else SpriteBase3D.ALPHA_CUT_DISABLED
		s.modulate.a = a
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		return
	for child in node.get_children():
		if child is GeometryInstance3D:
			(child as GeometryInstance3D).transparency = 1.0 - a

# --- The mouse ----------------------------------------------------------------

## The cell under the mouse: a unit's body if it's over one (front ones first),
## otherwise the ground
func cell_at(screen: Vector2) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_z := -INF
	for u in _mirrors:
		if not is_instance_valid(u) or not u.stats.is_alive():
			continue
		var r: Rect2 = _mirrors[u].screen_rect(_cam, _scale())
		if r.has_point(screen) and _mirrors[u].position.z > best_z:
			best_z = _mirrors[u].position.z
			best = u.grid_position
	if best != Vector2i(-1, -1):
		return best
	var p := screen / _scale()
	var from := _cam.project_ray_origin(p)
	var dir := _cam.project_ray_normal(p)
	if absf(dir.y) < 0.0001:
		return Vector2i(-1, -1)
	var t := -from.y / dir.y
	var hit := from + dir * t
	var cell := Vector2i(floori(hit.x), floori(hit.z))
	return cell if grid.is_valid_position(cell) else Vector2i(-1, -1)

## Canvas units per viewport pixel
func _scale() -> Vector2:
	return View3D.CANVAS / Vector2(_view.size)

## Where a point in the scene lands on the screen
func screen_of(p: Vector3) -> Vector2:
	return _cam.unproject_position(p) * _scale()

func _update_hover() -> void:
	var cell := cell_at(get_viewport().get_mouse_position())
	_cursor.visible = cell != Vector2i(-1, -1)
	if _cursor.visible:
		_cursor.position = Vector3(cell.x + 0.5, 0.025, cell.y + 0.5)
	if cell != _hovered:
		_hovered = cell
		if cell != Vector2i(-1, -1):
			EventBus.cell_hovered.emit(cell)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var cell := cell_at(event.position)
		if cell != Vector2i(-1, -1):
			get_viewport().set_input_as_handled()
			EventBus.cell_clicked.emit(cell)

# --- Pieces -------------------------------------------------------------------

func _tile(pos: Vector2i, y: float, size: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	m.mesh = plane
	m.material_override = _unlit(Color.WHITE, true)
	m.position = Vector3(pos.x + 0.5, y, pos.y + 0.5)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	_world.add_child(m)
	return m

func _outline_tile() -> MeshInstance3D:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for p in [Vector2(-0.47, -0.47), Vector2(0.47, -0.47), Vector2(0.47, 0.47), Vector2(-0.47, 0.47), Vector2(-0.47, -0.47)]:
		im.surface_add_vertex(Vector3(p.x, 0, p.y))
	im.surface_end()
	var m := MeshInstance3D.new()
	m.mesh = im
	m.material_override = _unlit(Color(1, 0.95, 0.75, 0.9), true)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m

static func _unlit(color: Color, see_through: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	if see_through:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.disable_fog = true
	return m

func ring_texture() -> ImageTexture:
	if _ring_tex == null:
		var n := 48
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var d := Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0).length() / (n / 2.0)
				var c := Color(0, 0, 0, 0)
				if d <= 0.78:
					c = Color(1, 1, 1, 0.35)
				elif d <= 0.92:
					c = Color(1, 1, 1, 1)
				elif d <= 1.0:
					c = Color(0.04, 0.03, 0.04, 0.85)
				img.set_pixel(x, y, c)
		_ring_tex = ImageTexture.create_from_image(img)
	return _ring_tex

## One unit in 3D: its sprite frame as it is this instant, its team ring, its
## selection glow; and at night, if it carries a light, the light
class UnitMirror extends Node3D:
	const FIG_SCALE := 0.7           # Figure3D stands 1.7 m; a grid unit about 1.2 m
	const TURN := 10.0               # how fast a figure turns to where it's going
	const REST_YAW := 0.55           # idle figures turn this far from side-on toward the camera

	var unit: Unit
	var sprite: Sprite3D             # for anything without a 3D figure
	var pivot: Node3D                # turns the figure to face where it walks
	var figure: Figure3D
	var ring: MeshInstance3D
	var select: MeshInstance3D
	var lamp: OmniLight3D
	var _last := Vector3.INF
	var _heading := 0.0              # the way the figure faces, as a yaw (0 = +X)
	var _hp := -1
	var _down := false

	func setup(u: Unit, night: bool, ring_tex: Texture2D) -> void:
		unit = u
		var cfg := BattleFigure.config_for(u)
		if cfg.is_empty():
			sprite = Map3D.standing_sprite(null, 2.0 / CELL)
			add_child(sprite)
		else:
			pivot = Node3D.new()
			add_child(pivot)
			figure = Figure3D.make(cfg)
			pivot.add_child(figure)
			figure.setup(cfg, 1.0 if u.is_player_controlled else -1.0)
			figure.team = u.team_color()
			figure.use_outline(Map3D._ink(0.014 / FIG_SCALE))
			# Party face east, enemies west, both turned a little toward the camera
			_heading = -REST_YAW if u.is_player_controlled else PI + REST_YAW
			_hp = u.stats.current_hp
		ring = MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(0.82, 0.82)
		ring.mesh = plane
		var rm := BattleView3D._unlit(u.team_color(), true)
		rm.albedo_texture = ring_tex
		rm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		ring.material_override = rm
		ring.position.y = 0.015
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		select = MeshInstance3D.new()
		var sp := PlaneMesh.new()
		sp.size = Vector2(1.0, 1.0)
		select.mesh = sp
		select.material_override = BattleView3D._unlit(Constants.TILE_HIGHLIGHT_COLOR_SELECTED, true)
		select.position.y = 0.011
		select.visible = false
		add_child(select)
		# A figure's staff or relic carries its own light; a sprite needs a lamp
		if night and sprite and u.sprite_kind in ["cleric", "priest"]:
			lamp = OmniLight3D.new()
			lamp.light_color = Color("#ffd27a") if u.sprite_kind == "cleric" else Color("#ff6a3a")
			lamp.light_energy = 0.9
			lamp.omni_range = 2.4
			lamp.position = Vector3(0.25, 1.0, 0.3)
			add_child(lamp)
		sync()

	func sync() -> void:
		var s: Sprite2D = unit.sprite
		if s == null:
			return
		# Feet where the 2D sprite's feet are, a little forward of anything on its tile
		var feet := s.global_position
		position = Vector3(feet.x / CELL, 0, feet.y / CELL + 0.02)
		var tint: Color = unit.modulate * s.modulate
		if figure:
			_sync_figure(tint, s)
		else:
			_sync_sprite(tint, s)
		ring.visible = unit.stats.is_alive() and unit.visible
		ring.scale = Vector3.ONE * unit.scale.x
		(ring.material_override as StandardMaterial3D).albedo_color.a = unit.modulate.a
		var sel := unit.get_node_or_null("SelectionRing") as ColorRect
		select.visible = sel != null
		if sel:
			# Under the body as it walks: the cell's centre is just behind the feet
			select.position = Vector3(0, 0.011, -(57.0 / CELL - 0.5) - 0.02)
			(select.material_override as StandardMaterial3D).albedo_color.a = 0.55 * sel.modulate.a
		if lamp:
			lamp.visible = unit.stats.is_alive()

	func _sync_sprite(tint: Color, s: Sprite2D) -> void:
		sprite.texture = s.texture
		sprite.hframes = s.hframes
		sprite.vframes = s.vframes
		sprite.frame = s.frame
		sprite.flip_h = s.flip_h
		var fs := Vector2(s.texture.get_size()) / Vector2(s.hframes, s.vframes) if s.texture else Vector2.ONE
		# A 2D sprite drawn from its top-left at `offset`; here it's centred, y up
		sprite.offset = Vector2(fs.x / 2.0 + s.offset.x, -s.offset.y - fs.y / 2.0) if not s.centered else Vector2.ZERO
		sprite.pixel_size = s.global_scale.x / CELL
		sprite.modulate = tint
		var fading := tint.a < 0.99
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if fading else SpriteBase3D.ALPHA_CUT_DISCARD

	## The 3D figure: walks (if rigged) or runs while the 2D unit moves, turning toward where it's going;
	## flinches when its HP drops; kneels and fades when it falls
	func _sync_figure(tint: Color, s: Sprite2D) -> void:
		var delta := get_process_delta_time()
		# Bosses are drawn bigger (their sprite's scale over the grid's 2x)
		pivot.scale = Vector3.ONE * FIG_SCALE * (s.scale.x / 2.0) * unit.scale.x
		var rigged := figure as RiggedFigure3D
		var gait := "walk" if rigged else "run"
		if rigged and unit.stats.is_alive():
			# The 2D unit sets the pace (Unit.move_to), so it has to match the stride
			unit.set_meta("step_seconds", rigged.walk_seconds(pivot.scale.x))
		var step := Vector3.ZERO if _last == Vector3.INF else position - _last
		_last = position
		var moving := step.length() > 0.0005 and unit.stats.is_alive()
		if moving:
			_heading = atan2(-step.z, step.x)
		elif not _down and figure.current() == "idle":
			# Back to the resting turn toward the camera, on the side it last faced
			var east := cos(_heading) >= 0.0
			_heading = lerp_angle(_heading, -REST_YAW if east else PI + REST_YAW, minf(1.0, delta * 2.0))
		# Figure3D already turns enemies to face west; the pivot turns the rest
		var base := 0.0 if figure.dir > 0 else PI
		pivot.rotation.y = lerp_angle(pivot.rotation.y, _heading - base, minf(1.0, delta * TURN))

		if not unit.stats.is_alive():
			if not _down:
				_down = true
				figure.play("fall", "")
		else:
			if _down:
				_down = false            # back up (a retry, or rising again)
				figure.loop("idle")
			var hp := unit.stats.current_hp
			if hp < _hp and not moving:
				figure.play("hit")
			_hp = hp
			var anim := figure.current()
			if moving and anim != gait:
				figure.loop(gait)
			elif not moving and anim == gait:
				figure.loop("idle")
		# The 2D hit flash (a red-hot modulate) as a flash of light
		figure.set_flash(clampf(s.modulate.r - 1.0, 0.0, 1.0) * 0.7)
		if tint.a < 0.99 or figure.has_meta("faded"):
			figure.set_meta("faded", true)
			figure.set_fade(tint.a)
		visible = unit.visible

	## Roughly where the body is on screen (for the mouse)
	func screen_rect(cam: Camera3D, scale: Vector2) -> Rect2:
		var h := 0.0
		if figure:
			h = 1.7 * pivot.scale.y * 0.9
		elif sprite.texture:
			h = Vector2(sprite.texture.get_size()).y / sprite.vframes * sprite.pixel_size * 0.8
		if h <= 0.0:
			return Rect2()
		var foot := cam.unproject_position(global_position) * scale
		var head := cam.unproject_position(global_position + Vector3(0, h, 0)) * scale
		var w := absf(foot.y - head.y) * 0.45
		return Rect2(Vector2(foot.x - w / 2.0, head.y), Vector2(w, foot.y - head.y))

## HP bars under each unit and the floating text (damage, MISS, +heal) over it,
## drawn crisp over the scaled-up scene
class Overlay extends Node2D:
	var view: BattleView3D

	func _draw() -> void:
		var font := ThemeDB.fallback_font
		for u in view._mirrors:
			if not is_instance_valid(u):
				continue
			var m: UnitMirror = view._mirrors[u]
			var feet := view.screen_of(m.global_position)
			var bar: ProgressBar = u.health_bar
			if bar and u.stats.is_alive() and u.modulate.a > 0.05:
				var k := clampf(view.cam2d.zoom.x, 0.6, 1.6)
				var size := Vector2(48, 7) * k
				var r := Rect2(feet + Vector2(-size.x / 2.0, 4.0 * k), size)
				draw_rect(r.grow(1), Color(0.05, 0.04, 0.05, u.modulate.a))
				var fill := r
				fill.size.x *= clampf(bar.value / maxf(bar.max_value, 1.0), 0.0, 1.0)
				var c: Color = u.team_color()
				c.a = u.modulate.a
				draw_rect(fill, c)
			for child in u.get_children():
				if child is Label and child.visible:
					var l := child as Label
					var head := view.screen_of(m.global_position + Vector3(0, 1.0, 0))
					var at := head + Vector2(-20, (l.position.y - Constants.GRID_CELL_SIZE / 4.0))
					var size := l.get_theme_font_size("font_size")
					var col := l.modulate
					draw_string_outline(font, at, l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0, 0, 0, col.a))
					draw_string(font, at, l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
