extends CanvasLayer
class_name AreaView3D

## An exploration area in 3D, for an area whose JSON has "map_3d": true: the battle
## maps' world (Map3D, with Town3D's pieces) and the clash figures walking in it.
##
## As with BattleView3D, the area itself still runs in 2D underneath: Player, Follower,
## the props, collision, triggers and talking are untouched and simply not drawn. This
## view mirrors them every frame:
##   the map is built from the area's rows (out of doors, or a room if it's walled "w");
##   Aldric is his rigged figure, walking at the pace of his stride; Gristle is the
##   rigged horse; everyone else is their clash figure, turning to where they go,
##   and to Aldric while he talks to them;
##   the camera follows the 2D camera, closer in (VIEW_TILES tiles top to bottom);
##   the "!" over someone with news and the bubble over what Aldric can examine are
##   drawn over the top;
##   houses, trees and walls fade when Aldric or his party are behind them.
## 2D map pixel p is (p.x, p.y) / 16 on the ground: a tile is a metre.

const TILE := float(TileArt.TILE)
const VIEW_TILES := 9.0          # tiles the camera shows top to bottom
const ZOOM := 720.0 / (VIEW_TILES * TILE)    # the 2D camera's zoom that matches it
const FIG := 0.7                 # as BattleView3D.UnitMirror: figures about 1.2 m
const FADED := 0.32
const FADE_SPEED := 4.0
const PITCH := BattleView3D.PITCH
const FOV := BattleView3D.FOV

const KEEP := 4                  # built areas held for coming back to
const PREBUILD_AFTER := 1.0      # seconds after arriving before the next areas are built

## Built worlds by area id: {rows, built}. Areas met again are put back, not rebuilt, and
## the areas a door or road leads to are built ahead, off the main thread, while Aldric
## looks around, so walking on into them is quick.
static var _cache := {}
static var _order: Array = []    # ids, the most recent last
static var _task := -1
static var _task_id := ""
static var _task_rows: Array = []
static var _task_built := {}

var area: Node                   # Area
var _area_id := ""
var _built := {}
var _container: View3D
var _view: SubViewport
var _world: Node3D
var _cam: Camera3D
var _overlay: Overlay
var _walkers: Array = []         # Walker
var _occluders: Array = []
var _indoor := false
var _cam_at := Vector2.INF       # where the camera looks, map pixels, eased after Aldric

## How fast Aldric walks here, in map pixels a second: his stride at the figures' size
static func pace() -> float:
	return TILE * RiggedFigure3D.WALK_STRIDE * RiggedFigure3D.WALK_RATE * RiggedFigure3D.HEIGHT / PlateRig.HEIGHT * FIG

static func attach(a: Node) -> AreaView3D:
	var v := AreaView3D.new()
	v.layer = 0
	v.area = a
	a.add_child(v)
	v._build()
	return v

func _build() -> void:
	_container = View3D.new()
	add_child(_container)
	_view = _container.view
	_world = Node3D.new()
	_view.add_child(_world)

	_area_id = GameState.current_area_id
	var built := _take(_area_id, area.rows)
	_built = built
	_world.add_child(built.root)
	_occluders = built.occluders
	_indoor = built.get("indoor", false)
	_light(Color(area.data.tint) if area.data.has("tint") else Color.WHITE)

	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.near = 0.5
	_cam.far = 300.0
	_world.add_child(_cam)

	_add(area.player, "knight")
	for child in area.entities.get_children():
		if child is Follower:
			_add(child, child.sprite_kind)
	for def in area.data.get("props", []):
		if def.has("id") and area.prop_nodes.has(def.id):
			_add(area.prop_nodes[def.id], def.sprite, def)
	# Props without an id aren't kept by Area: find their nodes by where they stand
	for child in area.entities.get_children():
		if child is Node2D and not (child is Player) and not (child is Follower) and not _has(child):
			var def = _def_at(child.position)
			if def != null:
				_add(child, def.sprite, def)

	_overlay = Overlay.new()
	_overlay.view = self
	add_child(_overlay)
	_sync_camera()
	get_tree().create_timer(PREBUILD_AFTER).timeout.connect(_prebuild_next)
	var root := get_tree().root
	if not root.tree_exiting.is_connected(forget):
		root.tree_exiting.connect(forget)

func _exit_tree() -> void:
	if _built.is_empty():
		return
	# Back to how it was built, then kept for coming back
	for o in _occluders:
		var node: Node = o.node
		node.remove_meta("alpha")
		for child in node.find_children("*", "GeometryInstance3D", true, false):
			(child as GeometryInstance3D).transparency = 0.0
	var root: Node = _built.root
	root.get_parent().remove_child(root)
	_keep(_area_id, area.rows, _built)
	_built = {}

## The area's world: kept or built ahead if there is one for these rows, else built now
static func _take(id: String, rows: Array) -> Dictionary:
	settle()
	if _cache.has(id):
		var entry: Dictionary = _cache[id]
		_cache.erase(id)
		_order.erase(id)
		if entry.rows == rows:
			return entry.built
		entry.built.root.free()
	return Map3D.build(rows, false)

static func _keep(id: String, rows: Array, built: Dictionary) -> void:
	if _cache.has(id):
		_cache[id].built.root.free()
		_order.erase(id)
	_cache[id] = {"rows": rows, "built": built}
	_order.append(id)
	while _order.size() > KEEP:
		var old: String = _order.pop_front()
		_cache[old].built.root.free()
		_cache.erase(old)

## Wait for a world being built ahead, and keep it. Map3D's builders share caches, so
## nothing else builds while one is underway.
static func settle() -> void:
	if _task == -1:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if not _task_built.is_empty():
		_keep(_task_id, _task_rows, _task_built)
	_task_built = {}

static func _build_ahead() -> void:
	KitFigure3D.warm()                # the people's models, loaded and cut, once
	_task_built = Map3D.build(_task_rows, false)

## Build, one at a time in the background, the areas this one leads to
func _prebuild_next() -> void:
	if not is_inside_tree():
		return
	if _task != -1:
		if not WorkerThreadPool.is_task_completed(_task):
			get_tree().create_timer(0.5).timeout.connect(_prebuild_next)
			return
		settle()
	for id in _exits(area.data):
		if id == _area_id or _cache.has(id):
			continue
		var data = GameState.load_json("res://data/areas/%s.json" % id)
		if not (data is Dictionary) or not data.get("map_3d", false):
			continue
		_task_id = id
		_task_rows = data.get("map", ["."])
		_task = WorkerThreadPool.add_task(_build_ahead, false, "build area " + id)
		get_tree().create_timer(0.5).timeout.connect(_prebuild_next)
		return

## Let the kept worlds go (at quit, so they don't show as leaks)
static func forget() -> void:
	settle()
	for id in _cache:
		_cache[id].built.root.free()
	_cache.clear()
	_order.clear()

## Area ids that any action in this area's data leads to
static func _exits(v, out: Array = []) -> Array:
	if v is Dictionary:
		if v.get("type", "") == "area" and v.has("id") and not (v.id in out):
			out.append(v.id)
		for k in v:
			_exits(v[k], out)
	elif v is Array:
		for e in v:
			_exits(e, out)
	return out

func _has(node: Node) -> bool:
	for w in _walkers:
		if w.source == node:
			return true
	return false

func _def_at(pos: Vector2):
	for def in area.data.get("props", []):
		if not def.has("sprite") or not GameState.check(def.get("if", "")):
			continue
		var at: Vector2 = (Vector2(def.pos[0], def.pos[1]) + Vector2(0.5, 1.0)) * TILE - Vector2(0, 2)
		if at.distance_to(pos) < 1.0:
			return def
	return null

func _add(source: Node2D, kind: String, def: Dictionary = {}) -> void:
	var w := Walker.new()
	_world.add_child(w)
	w.setup(source, kind, def, self)
	_walkers.append(w)

func _light(tint: Color) -> void:
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#5f7fa0")
	sky_mat.sky_horizon_color = Color("#d6c69c")
	sky_mat.ground_horizon_color = Color("#a8a87a")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 0.45
	env.ssao_intensity = 1.5
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.03
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	sun.shadow_blur = 0.35
	if _indoor:
		# Dim and warm inside: the room's own lights do the rest
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("#0b0908")
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = tint
		env.ambient_light_energy = 0.55
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.tonemap_exposure = 1.05
		sun.light_color = tint.lerp(Color(1.0, 0.85, 0.65), 0.5)
		sun.light_energy = 0.55
	else:
		env.background_mode = Environment.BG_SKY
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.5
		env.ambient_light_sky_contribution = 0.6
		env.fog_enabled = true
		env.fog_light_color = Color("#b8b8a0")
		env.fog_density = 0.0035
		env.tonemap_exposure = 0.95
		sun.light_color = Color(1.0, 0.9, 0.75)
		sun.light_energy = 1.4
	var we := WorldEnvironment.new()
	we.environment = env
	_world.add_child(we)
	_world.add_child(sun)
	sun.look_at_from_position(Vector3(-6, 10, 12), Vector3(2, 0, 0))

func _process(_delta: float) -> void:
	_sync_camera()
	for w in _walkers.duplicate():
		if not is_instance_valid(w.source):
			w.queue_free()
			_walkers.erase(w)
		else:
			w.sync()
	_sync_occluders()
	_overlay.queue_redraw()

## The camera follows Aldric as his 2D camera would (eased, kept inside the map), but
## from where he is drawn this frame rather than where the last physics tick left him:
## following those 60 Hz steps on a faster screen judders, and reads as a blur.
func _sync_camera() -> void:
	var cam: Camera2D = area.player.camera
	var me: Walker = walker_of(area.player)
	var to: Vector2 = me.drawn() if me else area.player.position
	var half := get_viewport().get_visible_rect().size / cam.zoom / 2.0
	to.x = clampf(to.x, cam.limit_left + half.x, maxf(cam.limit_left + half.x, cam.limit_right - half.x))
	to.y = clampf(to.y, cam.limit_top + half.y, maxf(cam.limit_top + half.y, cam.limit_bottom - half.y))
	if _cam_at == Vector2.INF or _cam_at.distance_to(to) > 6.0 * TILE:
		_cam_at = to
	else:
		_cam_at = _cam_at.lerp(to, 1.0 - exp(-cam.position_smoothing_speed * get_process_delta_time()))
	var c := _cam_at
	# A little north of it: roofs and trees stand up off the back rows
	var target := Vector3(c.x / TILE, 0, c.y / TILE - 0.5)
	var p := deg_to_rad(PITCH)
	var d := 1.18 * VIEW_TILES * sin(p) / (2.0 * tan(deg_to_rad(FOV) / 2.0))
	_cam.position = target + Vector3(0, sin(p), cos(p)) * d
	_cam.look_at(target, Vector3.UP)

func _sync_occluders() -> void:
	var behind: Array = []
	for w in _walkers:
		# Only Aldric and his party: townsfolk standing behind a house would keep it faded
		if w.visible and (w.source is Player or w.source is Follower):
			behind.append(Vector2i(floori(w.position.x), floori(w.position.z - 0.2)))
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
		var a := move_toward(now, FADED if hides else 1.0, step)
		if is_equal_approx(now, a) and node.has_meta("alpha"):
			continue
		if a > 0.995:
			a = 1.0
		node.set_meta("alpha", a)
		for child in node.find_children("*", "GeometryInstance3D", true, false):
			(child as GeometryInstance3D).transparency = 1.0 - a

## Where a point of the world lands on the canvas
func screen_of(p: Vector3) -> Vector2:
	return _container.to_canvas(_cam.unproject_position(p))

func walker_of(node: Node) -> Walker:
	for w in _walkers:
		if w.source == node:
			return w
	return null

## One person or animal: their figure where their 2D node stands, walking when it moves
class Walker extends Node3D:
	const TURN := 10.0
	const REST_YAW := 0.55
	const HORSE_TURN := 7.0
	# Metres a second a planted hoof travels at life size, measured from Gristle's clips
	const WALK := 0.80
	const TROT := 2.35               # as HorseFigure2D
	const TROT_FROM := 1.1           # ground speed (m/s at his size) where he breaks into a trot
	const HORSE_MODEL := "res://assets/models/gristle/gristle.glb"

	var source: Node2D
	var kind := ""
	var view: AreaView3D
	var pivot: Node3D
	var figure: Figure3D
	var horse: Node3D
	var horse_ap: AnimationPlayer
	var corpse := false
	var height := 1.25               # metres to the top of the head
	var _yaw := 0.0                  # the way it faces (0 is +X, screen right)
	var _last := Vector3.INF
	var _still := 1.0
	var _speed := 0.0                # smoothed ground speed, metres a second
	var _tick_from := Vector2.INF    # the source's position at the last two physics ticks
	var _tick_to := Vector2.INF

	func setup(s: Node2D, k: String, def: Dictionary, v: AreaView3D) -> void:
		source = s
		process_physics_priority = 1000      # after everyone has moved this tick
		kind = k
		view = v
		pivot = Node3D.new()
		add_child(pivot)
		corpse = def.get("corpse", false)
		var face: String = def.get("face", "left" if def.get("flip", false) else "down")
		_yaw = {"left": PI, "right": 0.0, "up": PI / 2.0, "down": -PI / 2.0}.get(face, 0.0)
		if kind == "crow":
			# A crow on the ground, pecking now and then
			horse = Town3D.crow()
			pivot.add_child(horse)
			height = 0.35
			_yaw = PI if def.get("flip", false) else _yaw
		elif kind == "horse":
			horse = (RiggedFigure3D.kept(HORSE_MODEL) as PackedScene).instantiate()
			horse.rotation.y = PI / 2.0      # the model looks along +Z
			pivot.add_child(horse)
			pivot.scale = Vector3.ONE * FIG
			_tone_horse(horse)
			horse_ap = horse.find_children("*", "AnimationPlayer", true, false)[0]
			for clip in ["idle", "walk", "trot"]:
				horse_ap.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
			horse_ap.play("idle")
			height = 1.25
		else:
			var cfg := CharacterDesigns._config(kind)
			if kind == "knight" and source is Player:
				var id := "aldric"
				if GameState.is_party_unit(id):
					cfg = CharacterDesigns.dressed_config(kind, GameState.gear_look(GameState.equipped(id)))
			figure = Figure3D.make(cfg)
			pivot.add_child(figure)
			figure.setup(cfg, 1.0)
			figure.use_outline(Map3D._ink(0.014 / FIG))
			var small := kind == "crow"
			pivot.scale = Vector3.ONE * FIG * (0.45 if small else 1.0)
			height = (0.45 if small else 1.3)
			if kind == "sick_man" or kind == "sick_girl":
				height = 0.5                  # lying on his pallet
			if figure is RiggedFigure3D:
				figure.loop("stand")
			if corpse:
				# Lying where he fell, on his side
				pivot.rotation = Vector3(0, 0, PI / 2.0)
				pivot.position = Vector3(-0.5, 0.12, 0)
				height = 0.4
		sync()

	static func _tone_horse(model: Node3D) -> void:
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (mi as MeshInstance3D).mesh
			for i in mesh.get_surface_count():
				var src := mesh.surface_get_material(i) as StandardMaterial3D
				if src == null:
					continue
				var m: StandardMaterial3D = src.duplicate()
				var c := m.albedo_color
				RiggedFigure3D.matte(m)
				if m.metallic < 0.1:
					m.albedo_color = c
					m.roughness = maxf(m.roughness, 0.9) if m.roughness >= 0.5 else 0.4
				m.next_pass = Map3D._ink(0.014 / FIG)
				(mi as MeshInstance3D).set_surface_override_material(i, m)

	## People move in physics ticks (60 a second); the screen draws more often than that.
	## Drawn where they were at the last tick, they'd jump, pause and jump: so they're
	## drawn between their last two ticks' positions instead.
	func _physics_process(_delta: float) -> void:
		if not is_instance_valid(source):
			return
		var now := source.position
		# A jump (a door, a cutscene placing him) isn't eased
		if _tick_to == Vector2.INF or now.distance_to(_tick_to) > 2.0 * TILE:
			_tick_from = now
		else:
			_tick_from = _tick_to
		_tick_to = now

	## Where the source is drawn this frame, map pixels
	func drawn() -> Vector2:
		if _tick_to == Vector2.INF or source.position.distance_to(_tick_to) > 0.01:
			return source.position     # moved outside physics (a tween): as it is
		return _tick_from.lerp(_tick_to, Engine.get_physics_interpolation_fraction())

	func sync() -> void:
		var delta := get_process_delta_time()
		var p := drawn()
		position = Vector3(p.x / TILE, 0, p.y / TILE)
		visible = source.visible
		if corpse:
			return
		var step := Vector3.ZERO if _last == Vector3.INF else position - _last
		_last = position
		var moving := step.length() > 0.0005
		if source is Player:
			# What he really moved, so he stands still against a wall
			var body := source as Player
			moving = body.get_real_velocity().length() > 4.0 and body.velocity != Vector2.ZERO
			if body.velocity != Vector2.ZERO:
				_yaw = atan2(-body.velocity.y, body.velocity.x)
		elif moving:
			_yaw = atan2(-step.z, step.x)
		if moving:
			_still = 0.0
		else:
			_still += delta
		var settled := _still > 0.15
		# Someone Aldric is talking to turns to him
		if settled and Dialogue.is_active and not (source is Player) and not (source is Follower):
			var me := view.area.player.position as Vector2
			if me.distance_to(p) < 40.0:
				_yaw = atan2(-(me.y - p.y), me.x - p.x)
		if horse and kind == "crow":
			pivot.rotation.y = _yaw
			var t := Time.get_ticks_msec() / 1000.0 + float(get_instance_id() % 97)
			var peck := clampf(sin(t * 1.3) * 4.0 - 3.0, 0.0, 1.0)
			horse.get_child(0).rotation.z = -peck * 0.7
			return
		if horse:
			_sync_horse(delta, moving, settled, step)
			return
		var rigged := figure is RiggedFigure3D
		var gait := "walk" if rigged else "run"
		var rest := "stand" if rigged else "idle"
		var anim := figure.current()
		if not settled and anim != gait:
			figure.loop(gait)
		elif settled and anim == gait:
			figure.loop(rest)
		# At rest, turned a little toward the camera from side-on (as in battle)
		var yaw := _yaw
		if settled:
			var across := cos(_yaw)
			yaw = _yaw - (REST_YAW + (RiggedFigure3D.TURN if rigged else 0.0)) * across
		pivot.rotation.y = lerp_angle(pivot.rotation.y, yaw, minf(1.0, delta * TURN))

	func _sync_horse(delta: float, moving: bool, settled: bool, step: Vector3) -> void:
		# Speed from the physics step, not this frame's: frames and physics ticks don't
		# line up, so a frame's step swings between nothing and a tick and a half
		var v := 0.0
		if source is Follower:
			v = (source as Follower).moved.length() / TILE
		elif moving and delta > 0.0:
			v = step.length() / delta
		_speed = lerpf(_speed, 0.0 if settled else v, minf(1.0, delta * 6.0))
		var anim := "idle"
		var rate := 1.0
		if not settled:
			# Hooves keep pace with the ground: walk when slow, trot to keep up with Aldric
			if _speed < TROT_FROM:
				anim = "walk"
				rate = clampf(_speed / (WALK * FIG), 0.6, 1.8)
			else:
				anim = "trot"
				rate = clampf(_speed / (TROT * FIG), 0.6, 1.5)
		if horse_ap.current_animation != anim:
			horse_ap.play(anim, 0.3)
		horse_ap.speed_scale = rate
		# At rest side-on, a little toward the camera
		var yaw := _yaw
		if settled:
			yaw = _yaw - 0.35 * cos(_yaw)
		pivot.rotation.y = lerp_angle(pivot.rotation.y, yaw, minf(1.0, delta * HORSE_TURN))

	## The top of the head, for a marker over it
	func head() -> Vector3:
		return global_position + Vector3(0, height, 0)

## The "!" over people with news and the bubble over what Aldric can examine
class Overlay extends Node2D:
	var view: AreaView3D
	var _tex: Texture2D

	func _draw() -> void:
		if _tex == null:
			_tex = PixelSprites.get_texture("bubble")
		var a: Node = view.area
		var bob := sin(Time.get_ticks_msec() / 700.0 * PI) * 3.0
		for m in a._markers:
			var marker: Node2D = m.marker
			if not marker.visible or not is_instance_valid(marker.get_parent()):
				continue
			var w: Walker = view.walker_of(marker.get_parent())
			if w == null or not w.visible:
				continue
			_bubble(view.screen_of(w.head() + Vector3(0, 0.3, 0)) + Vector2(0, bob), 2.0)
		var target = a.bubble_target
		if target != null and a._bubble.visible:
			var at := Vector3.ZERO
			var w: Walker = view.walker_of(target.get("node")) if target.has("node") else null
			if w:
				at = w.head() + Vector3(0, 0.3, 0)
			else:
				var pt: Vector2 = target.point
				at = Vector3(pt.x / TILE, 0.9, (pt.y + 6.0) / TILE)
			_bubble(view.screen_of(at), 1.5)

	## The bubble (drawn in the middle of its texture) centred on `at`
	func _bubble(at: Vector2, k: float) -> void:
		var size := _tex.get_size() * k
		draw_texture_rect(_tex, Rect2(at - size / 2.0, size), false)
