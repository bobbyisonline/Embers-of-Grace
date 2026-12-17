extends Node2D

## An exploration area, built entirely from data/areas/<id>.json:
##   "name":     shown when you arrive
##   "map":      ASCII rows, one character per 16px tile (see TileArt.LEGEND)
##   "music":    track to play (see assets/music/README.md)
##   "spawns":   {"start": [x, y], ...}  where the player can appear
##   "props":    things to look at or talk to: {"pos", "sprite"?, "if"?, "talk": [entries]}
##   "triggers": tile rectangles that fire when walked into: {"rect": [x,y,w,h], "if"?, "once"?, ...}
##   "on_enter": entries that run on arrival (each may have "if" and "once")
##   "player_3d": true draws Aldric as his rigged, animated figure (HeroFigure2D); trial
##   "map_3d": true shows the whole area in 3D (AreaView3D), in the battle maps' style:
##     the map, Aldric, his followers and everyone in it; the 2D area runs on unseen
##   "followers": who walks behind Aldric: [{"sprite", "id", "if"?, "talk"?: [entries]}]
##     a horse with "figure_3d": true is drawn as the rigged horse (HorseFigure2D)
## People with something new to say have a "!" over them until they've said it.
## Everything else (objects, animals, bodies) shows one only when you're close enough.
## An "entry" may have "dialogue", "set", "give" and "action" (see GameState.run_entry).

const TILE := TileArt.TILE
const INTERACT_RADIUS := 14.0
const ANIMALS := ["horse", "crow"]

var data: Dictionary
var rows: Array = []
var map_w: int = 0
var map_h: int = 0

var player: Player
var entities: Node2D
var interactables: Array = []  # [{ "point": Vector2, "def": Dictionary }]
var prop_nodes: Dictionary = {}  # prop "id" -> Node2D, for props that move
var busy: bool = false
var in_3d: bool = false          # drawn by AreaView3D
var view_3d: AreaView3D
var bubble_target = null         # what the examine bubble is over, for AreaView3D

var _world_objects: Array = []
var _bubble: Sprite2D            # over the object you're about to examine
var _markers: Array = []         # [{ "def", "marker" }]: the "!" over each person
var _name_label: Label
var _title_card: AreaTitle

func _ready() -> void:
	data = GameState.load_json("res://data/areas/%s.json" % GameState.current_area_id)
	rows = data.get("map", ["."])
	map_h = rows.size()
	map_w = rows[0].length()
	in_3d = data.get("map_3d", false)
	Player.pace = AreaView3D.pace() if in_3d else Player.SPEED
	Sound.play_music_for(data)

	if not in_3d:
		_build_ground()
	_build_collision()

	entities = Node2D.new()
	entities.y_sort_enabled = true
	add_child(entities)

	if not in_3d:
		_spawn_world_objects()
	_spawn_props()
	_spawn_player()
	_spawn_followers()
	_build_ui()
	if in_3d:
		# The 2D area runs on underneath, unseen (and its collision with it)
		entities.visible = false
		view_3d = AreaView3D.attach(self)

	if data.has("tint") and not in_3d:
		var tint := CanvasModulate.new()
		tint.color = Color(data.tint)
		add_child(tint)

	# Hold Aldric still until the arrival tip (if any) has shown, so it never
	# pops up mid-walk. The title card plays at the same time, above the box.
	player.frozen = _has_on_enter()
	await get_tree().create_timer(0.35).timeout
	# Autosave on arrival, before anything that happens here
	if not GameState.is_transitioning:
		GameState.autosave()
	await _run_on_enter()
	player.frozen = false

# --- Building --------------------------------------------------------------

func _build_ground() -> void:
	var art := WorldArt.build(rows)
	_world_objects = art.objects
	var ground := Sprite2D.new()
	ground.texture = ImageTexture.create_from_image(art.ground)
	ground.centered = false
	ground.z_index = -10
	add_child(ground)

## Trees, buildings, wells and the like stand in the y-sorted layer, so
## characters can walk behind them
func _spawn_world_objects() -> void:
	var textures := {}
	for o in _world_objects:
		var img: Image = o.image
		var id := img.get_instance_id()
		if not textures.has(id):
			textures[id] = ImageTexture.create_from_image(img)
		var s := Sprite2D.new()
		s.texture = textures[id]
		s.centered = false
		s.offset = WorldArt.object_offset(img)
		s.position = o.base
		entities.add_child(s)
	_world_objects = []

func _build_collision() -> void:
	var body := StaticBody2D.new()
	add_child(body)
	for y in range(map_h):
		var row: String = rows[y]
		var x := 0
		while x < map_w:
			if TileArt.is_solid(row[x]):
				var start := x
				while x < map_w and TileArt.is_solid(row[x]):
					x += 1
				_add_box(body, Rect2(start * TILE, y * TILE, (x - start) * TILE, TILE))
			else:
				x += 1
	# Invisible walls around the edge of the map
	var w := map_w * TILE
	var h := map_h * TILE
	_add_box(body, Rect2(-TILE, -TILE, w + TILE * 2, TILE))
	_add_box(body, Rect2(-TILE, h, w + TILE * 2, TILE))
	_add_box(body, Rect2(-TILE, 0, TILE, h))
	_add_box(body, Rect2(w, 0, TILE, h))

func _add_box(body: StaticBody2D, rect: Rect2) -> void:
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	shape.shape = box
	shape.position = rect.position + rect.size / 2.0
	body.add_child(shape)

func _spawn_props() -> void:
	for def in data.get("props", []):
		if not GameState.check(def.get("if", "")):
			continue
		var tile := Vector2(def.pos[0], def.pos[1])
		var point := (tile + Vector2(0.5, 0.5)) * TILE

		if def.has("sprite"):
			var node := Node2D.new()
			node.position = (tile + Vector2(0.5, 1.0)) * TILE - Vector2(0, 2)
			var sprite := Sprite2D.new()
			node.add_child(sprite)
			# "face": down/up/left/right; "flip" is shorthand for facing left
			var face: String = def.get("face", "left" if def.get("flip", false) else "down")
			var corpse: bool = def.get("corpse", false)
			var anim := CharAnimator.attach(sprite, def.sprite, face, 1.0, not corpse)
			if corpse:
				# Lying where he fell, on his side
				anim.still = true
				anim.facing = "right"
				sprite.rotation_degrees = -90
				sprite.position = Vector2(-12, -3)
				sprite.modulate = Color(0.72, 0.66, 0.66)
			if def.get("solid", true):
				var body := StaticBody2D.new()
				var shape := CollisionShape2D.new()
				var circle := CircleShape2D.new()
				circle.radius = 5.0
				shape.shape = circle
				body.add_child(shape)
				node.add_child(body)
			entities.add_child(node)
			if def.has("id"):
				prop_nodes[def.id] = node
			point = node.position + Vector2(0, -6)
			if _is_person(def):
				_add_marker(node, def)

		if def.has("talk"):
			interactables.append({"point": point, "def": def})

## Someone who can be spoken to, as opposed to an object, an animal or a body
func _is_person(def: Dictionary) -> bool:
	return def.has("sprite") and def.has("talk") and not def.get("corpse", false) \
		and not ANIMALS.has(def.sprite)

## Story flag remembering that this person has been spoken to
func _spoken_flag(def: Dictionary) -> String:
	var who: String = def.id if def.has("id") else "%d_%d" % [int(def.pos[0]), int(def.pos[1])]
	return "spoke_%s_%s" % [GameState.current_area_id, who]

## Someone has news if what they'd say now is a one-time thing. People who only ever
## have one thing to say have news until they've been spoken to.
func _has_news(def: Dictionary) -> bool:
	for entry in def.talk:
		if _entry_allowed(entry):
			return entry.has("once") or (def.talk.all(func(e): return not e.has("once")) \
				and not GameState.has_flag(_spoken_flag(def)))
	return false

func _refresh_markers() -> void:
	for m in _markers:
		m.marker.visible = _has_news(m.def)

func _add_marker(node: Node2D, def: Dictionary) -> void:
	var marker := _make_bubble()
	marker.scale = Vector2.ONE
	marker.position = Vector2(0, -CharacterArt.height(def.sprite) - 9)
	node.add_child(marker)
	marker.visible = _has_news(def)
	_markers.append({"def": def, "marker": marker})
	var top := marker.position.y
	var bob := marker.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	bob.tween_property(marker, "position:y", top - 2.0, 0.7)
	bob.tween_property(marker, "position:y", top, 0.7)

func _make_bubble() -> Sprite2D:
	var bubble := Sprite2D.new()
	bubble.texture = PixelSprites.get_texture("bubble")
	bubble.scale = Vector2(0.5, 0.5)
	bubble.z_index = 50
	return bubble

func _spawn_player() -> void:
	player = Player.new()
	player.rigged = data.get("player_3d", false) and not in_3d
	var spawns: Dictionary = data.get("spawns", {})
	var spawn = spawns.get(GameState.current_spawn, spawns.get("start", [1, 1]))
	player.position = (Vector2(spawn[0], spawn[1]) + Vector2(0.5, 1.0)) * TILE - Vector2(0, 2)
	# Loading a save puts Aldric back exactly where he stood
	if GameState.pending_position != null:
		player.position = GameState.pending_position
		GameState.pending_position = null
	entities.add_child(player)
	if in_3d:
		player.camera.zoom = Vector2.ONE * AreaView3D.ZOOM

	# Keep the camera inside the map; on an axis where the map is smaller
	# than the screen, pin the camera so the map sits centered
	var view := get_viewport_rect().size / player.camera.zoom
	var map_px := Vector2(map_w, map_h) * TILE
	if map_px.x >= view.x:
		player.camera.limit_left = 0
		player.camera.limit_right = int(map_px.x)
	else:
		player.camera.limit_left = int((map_px.x - view.x) / 2.0)
		player.camera.limit_right = player.camera.limit_left + int(ceil(view.x))
	if map_px.y >= view.y:
		player.camera.limit_top = 0
		player.camera.limit_bottom = int(map_px.y)
	else:
		player.camera.limit_top = int((map_px.y - view.y) / 2.0)
		player.camera.limit_bottom = player.camera.limit_top + int(ceil(view.y))
	player.camera.reset_smoothing()

func _spawn_followers() -> void:
	var ahead: Node2D = player
	for def in data.get("followers", []):
		if not GameState.check(def.get("if", "")):
			continue
		var follower := Follower.new()
		follower.target = ahead
		follower.sprite_kind = def.sprite
		follower.rigged = def.sprite == "horse" and def.get("figure_3d", false) and not in_3d
		follower.shown_3d = in_3d
		var back := -26.0 if def.sprite == "horse" else -18.0
		if follower.rigged:
			back = -Follower.FIGURE_GAP
		follower.position = ahead.position + Vector2(back, -1)
		# Not inside a wall (a follower has no collision): then start where Aldric does
		var tile := Vector2i(floori(follower.position.x / TILE), floori((follower.position.y - 2.0) / TILE))
		if tile.y < 0 or tile.y >= map_h or tile.x < 0 or tile.x >= map_w \
				or TileArt.is_solid((rows[tile.y] as String)[tile.x]):
			follower.position = player.position
		entities.add_child(follower)
		if def.has("talk"):
			interactables.append({"point": follower.position, "def": def, "node": follower})
			if _is_person(def):
				_add_marker(follower, def)
		ahead = follower

func _build_ui() -> void:
	_bubble = _make_bubble()
	_bubble.visible = false
	add_child(_bubble)

	var ui := CanvasLayer.new()
	add_child(ui)

	# First visit: a large centered title card. Later visits: a small corner label.
	var seen_flag := "visited_" + GameState.current_area_id
	print("[Area] Entered %s (first visit: %s)" % [GameState.current_area_id, not GameState.has_flag(seen_flag)])
	if GameState.has_flag(seen_flag):
		_name_label = Label.new()
		_name_label.text = data.get("name", "")
		_name_label.position = Vector2(32, 24)
		_name_label.add_theme_font_override("font", Fonts.serif())
		_name_label.add_theme_font_size_override("font_size", 28)
		_name_label.add_theme_color_override("font_color", Color(0.95, 0.78, 0.45))
		_name_label.add_theme_constant_override("outline_size", 6)
		_name_label.add_theme_color_override("font_outline_color", Color.BLACK)
		ui.add_child(_name_label)
		var tween := create_tween()
		tween.tween_interval(2.0)
		tween.tween_property(_name_label, "modulate:a", 0.0, 1.2)
	else:
		GameState.set_flag(seen_flag)
		_title_card = AreaTitle.new()
		_title_card.title = data.get("name", "")
		ui.add_child(_title_card)

	var hint := Label.new()
	hint.text = "WASD / Arrows: walk     E / Space: talk, examine     Tab / Esc: menu"
	hint.position = Vector2(32, 680)
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	hint.add_theme_constant_override("outline_size", 4)
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	ui.add_child(hint)

## Where Aldric stands, for a save
func save_position() -> Vector2:
	return player.position

# --- Running ---------------------------------------------------------------

func _run_on_enter() -> void:
	for entry in data.get("on_enter", []):
		if not _entry_allowed(entry):
			continue
		busy = true
		var left := await _run(entry)
		if left:
			return
		busy = false

func _has_on_enter() -> bool:
	for entry in data.get("on_enter", []):
		if _entry_allowed(entry):
			return true
	return false

func _entry_allowed(entry: Dictionary) -> bool:
	if not GameState.check(entry.get("if", "")):
		return false
	if entry.has("once") and GameState.has_flag(entry.once):
		return false
	return true

## Run an entry. Returns true if it left this area.
func _run(entry: Dictionary) -> bool:
	if entry.has("once"):
		GameState.set_flag(entry.once)
	_refresh_markers()
	player.frozen = true
	if entry.has("move"):
		await _move_props(entry.move)
	var left := await GameState.run_entry(entry)
	if not left:
		_refresh_markers()
		player.frozen = false
	return left

## Walk props (by "id") to new tiles: {"brigand_a": [20, 6]}
func _move_props(moves: Dictionary) -> void:
	var tween := create_tween().set_parallel(true)
	for id in moves:
		var node: Node2D = prop_nodes.get(id)
		if node:
			var tile := Vector2(moves[id][0], moves[id][1])
			tween.tween_property(node, "position", (tile + Vector2(0.5, 1.0)) * TILE - Vector2(0, 2), 0.9)
	await tween.finished

func _process(_delta: float) -> void:
	var target = _find_interactable()
	_bubble.visible = target != null and not _is_person(target.def) and player.can_move() and not busy
	bubble_target = target
	if in_3d:
		_bubble.self_modulate.a = 0.0     # AreaView3D draws it, over the figure
	if _bubble.visible:
		var tall: bool = target.get("node") is Follower and target.node.rigged
		_bubble.position = target.point + Vector2(0, -18)
		if tall:    # over the horse, and over Aldric if he's behind it
			_bubble.position.y = minf(target.point.y - 40.0, player.position.y - 38.0)

func _physics_process(_delta: float) -> void:
	if busy or not player or not player.can_move():
		return
	var tile := Vector2i(floor(player.position.x / TILE), floor((player.position.y - 2) / TILE))
	for trig in data.get("triggers", []):
		var r: Array = trig.rect
		if tile.x < r[0] or tile.x >= r[0] + r[2] or tile.y < r[1] or tile.y >= r[1] + r[3]:
			continue
		if not _entry_allowed(trig):
			continue
		_fire_trigger(trig)
		return

func _fire_trigger(trig: Dictionary) -> void:
	busy = true
	if trig.has("push"):
		player.position += Vector2(trig.push[0], trig.push[1]) * TILE
	var left := await _run(trig)
	if not left:
		busy = false

func _find_interactable():
	if not player:
		return null
	var look := player.look_point()
	var best = null
	var best_dist := INTERACT_RADIUS
	for item in interactables:
		if item.has("node"):
			item.point = item.node.position + Vector2(0, -6)
		var near: Vector2 = item.point
		if item.get("node") is Follower:
			near = item.node.talk_point(look)
		var d: float = look.distance_to(near)
		if d < best_dist:
			best_dist = d
			best = item
	return best

func _unhandled_input(event: InputEvent) -> void:
	if busy or not player or not player.can_move():
		return
	if event.is_action_pressed("interact"):
		var target = _find_interactable()
		if target:
			get_viewport().set_input_as_handled()
			_interact(target.def)

func _interact(def: Dictionary) -> void:
	busy = true
	if _is_person(def):
		GameState.set_flag(_spoken_flag(def))
	# Use the first "talk" entry whose condition holds
	for entry in def.talk:
		if _entry_allowed(entry):
			var left := await _run(entry)
			if left:
				return
			break
	busy = false
