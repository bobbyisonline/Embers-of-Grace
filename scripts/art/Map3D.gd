class_name Map3D
extends RefCounted

## A battle map in 3D, built from the same ASCII rows (see TileArt.LEGEND) and the
## same art as the 2D map:
##   the ground is WorldArt's painted ground, laid flat, one tile = one metre;
##   houses become solid timber-and-plaster (or stone) blocks with gabled roofs, their
##   walls painted by WorldArt's own house drawing and roofs in its thatch or slate;
##   everything else that stands up (trees, the well, carts, graves...) is WorldArt's
##   sprite for it, stood upright on its spot and leaning back a little toward the
##   camera, so it casts a real shadow.
##
## Map space: tile (x, y) covers x..x+1, z = y..y+1 on the ground (y = 0); north is -Z.

const LEAN := 18.0                 # degrees standing sprites lean back toward the camera
const WALL_H := 1.0                # metres of wall per wall row
const RIDGE := 0.7                 # roof height over the walls, per tile of depth / 2
const EAVE := 0.14                 # how far roofs hang past the walls
const PX := 1.0 / WorldArt.TILE    # metres per map-art pixel
const MODELS := "TCbWgc"            # map tiles built as 3D models rather than sprites
const TREE_SCALE := 0.5             # Stage3D's 3.5 m trees, brought down to the grid

## Build it. Returns {"root": Node3D, "occluders": [{"node", "rect": Rect2i, "kind"}],
##   "doors": [Vector3]}. An occluder is something tall enough to hide what stands
##   just north of it; `rect` is the tiles it can hide (BattleView3D fades it).
static func build(rows: Array) -> Dictionary:
	var root := Node3D.new()
	var map := WorldArt._Map.new(rows)
	var occluders: Array = []
	var doors: Array = []

	# The ground, painted without the 2D shadows: the real ones fall on it here
	var ground_img: Image = WorldArt._paint_ground(map, [])
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(map.w, map.h)
	ground.mesh = plane
	ground.position = Vector3(map.w / 2.0, 0, map.h / 2.0)
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = ImageTexture.create_from_image(ground_img)
	gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	gm.roughness = 1.0
	gm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	ground.material_override = gm
	root.add_child(ground)

	# Beyond the map: hills rising away on every side, out to the horizon
	var land := FastNoiseLite.new()
	land.seed = map.w * 131 + map.h
	land.frequency = 0.09
	root.add_child(_hills(map, land))
	_edge_trees(root, map, land)

	# Houses
	var seen := {}
	for y in map.h:
		for x in map.w:
			var p := Vector2i(x, y)
			if seen.has(p) or not WorldArt.BUILDING.contains(map.at(x, y)):
				continue
			var house := _house(map, p, seen)
			root.add_child(house.node)
			occluders.append({"node": house.node, "rect": house.shadow_rect, "kind": "house"})
			doors.append_array(house.doors)

	# Trees and props as low-poly models; anything without one stays an upright sprite
	var rng := RandomNumberGenerator.new()
	rng.seed = map.w * 17 + map.h * 3
	for y in map.h:
		for x in map.w:
			var model := _prop(map.at(x, y), x, y, rng)
			if model == null:
				continue
			model.position += Vector3(x + 0.5, 0, y + 0.5)
			root.add_child(model)
			if map.at(x, y) == "T":
				occluders.append({"node": model, "rect": Rect2i(x, y - 1, 1, 2), "kind": "model"})
	var objects: Array = []
	WorldArt._collect_objects(map, objects, [])
	for o in objects:
		var base: Vector2 = o.base
		var tile := Vector2i(int(base.x / WorldArt.TILE), int((base.y - 1.0) / WorldArt.TILE))
		var ch: String = map.at(tile.x, tile.y)
		if WorldArt.BUILDING.contains(ch) or MODELS.contains(ch):
			continue   # a house or a model: built above
		var img: Image = o.image
		var s := standing_sprite(ImageTexture.create_from_image(img), PX)
		s.offset = Vector2(0, img.get_height() / 2.0 - CharacterArt.FEET_GAP)
		s.position = Vector3(base.x * PX, 0, base.y * PX)
		root.add_child(s)
		# Tall things can hide a unit behind them
		var tall := int(ceil(img.get_height() * PX * 0.75))
		if tall >= 2:
			occluders.append({"node": s, "rect": Rect2i(tile.x, tile.y - tall + 1, 1, tall), "kind": "sprite"})
	return {"root": root, "occluders": occluders, "doors": doors}

## An upright pixel-art sprite, leaning back toward the camera, lit and shadow-casting
static func standing_sprite(tex: Texture2D, pixel_size: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = pixel_size
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = true
	s.double_sided = true
	s.rotation.x = -deg_to_rad(LEAN)
	return s

# --- Houses -------------------------------------------------------------------

## A house from its tiles: the flood fill WorldArt._building uses, then walls and a
## gabled roof with the ridge running east-west, the door side facing south.
static func _house(map, start: Vector2i, seen: Dictionary) -> Dictionary:
	var stack: Array = [start]
	var tiles: Array = []
	while not stack.is_empty():
		var p: Vector2i = stack.pop_back()
		if seen.has(p) or map.at(p.x, p.y) == "" or not WorldArt.BUILDING.contains(map.at(p.x, p.y)):
			continue
		seen[p] = true
		tiles.append(p)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			stack.append(p + d)
	var x0 := 9999
	var y0 := 9999
	var x1 := -1
	var y1 := -1
	var stone := false
	var door_list: Array = []
	for p in tiles:
		x0 = mini(x0, p.x)
		y0 = mini(y0, p.y)
		x1 = maxi(x1, p.x)
		y1 = maxi(y1, p.y)
	for p in tiles:
		var ch: String = map.at(p.x, p.y)
		if ch in ["S", "r", "V"]:
			stone = true
		if ch in ["D", "X", "V"] and p.y == y1:
			door_list.append([p.x - x0, ch])
	var cols := x1 - x0 + 1
	var depth := y1 - y0 + 1
	var seed_value := CharacterArt._h(start.x, start.y)
	var wall_h := WALL_H
	var rise := RIDGE * depth / 2.0
	var node := Node3D.new()
	node.position = Vector3(x0, 0, y0)

	var front := _wall_material(cols, door_list, stone, seed_value)
	var side := _wall_material(depth, [], stone, seed_value + 5)
	var back := _wall_material(cols, [], stone, seed_value + 3)
	var roof := _roof_material(cols, depth, stone)
	var W := float(cols)
	var D := float(depth)

	# Walls: south (front), north (back), west and east
	_quad(node, front, Vector3(0, 0, D), Vector3(W, 0, D), Vector3(W, wall_h, D), Vector3(0, wall_h, D))
	_quad(node, back, Vector3(W, 0, 0), Vector3(0, 0, 0), Vector3(0, wall_h, 0), Vector3(W, wall_h, 0))
	_quad(node, side, Vector3(0, 0, 0), Vector3(0, 0, D), Vector3(0, wall_h, D), Vector3(0, wall_h, 0))
	_quad(node, side, Vector3(W, 0, D), Vector3(W, 0, 0), Vector3(W, wall_h, 0), Vector3(W, wall_h, D))
	# Gables
	for x in [0.0, W]:
		_tri(node, side, Vector3(x, wall_h, 0), Vector3(x, wall_h, D), Vector3(x, wall_h + rise, D / 2.0))
	# The roof, overhanging all round, a touch thick at the eaves
	var e := EAVE
	var drop := e * rise / (D / 2.0)
	var ridge_l := Vector3(-e, wall_h + rise, D / 2.0)
	var ridge_r := Vector3(W + e, wall_h + rise, D / 2.0)
	_quad(node, roof, Vector3(-e, wall_h - drop, D + e), Vector3(W + e, wall_h - drop, D + e), ridge_r, ridge_l)
	_quad(node, roof, Vector3(W + e, wall_h - drop, -e), Vector3(-e, wall_h - drop, -e), ridge_l, ridge_r)
	if not stone and seed_value % 2 == 0:
		_chimney(node, Vector3(W - 0.7, wall_h + rise * 0.5, D * 0.35))

	var doors: Array = []
	for d in door_list:
		doors.append(Vector3(x0 + d[0] + 0.5, 0.6, y1 + 1.25))
	# What it can hide: the rows just north of it, as far as its roof reaches up
	var reach := int(ceil((wall_h + rise) * 0.9))
	# (a column wider each side: off-centre, the camera sees it a little askew)
	return {"node": node, "shadow_rect": Rect2i(x0 - 1, y0 - reach, cols + 2, depth + reach), "doors": doors}

static func _chimney(node: Node3D, at: Vector3) -> void:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.28, 0.9, 0.28)
	m.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#7d6a5e")
	mat.roughness = 1.0
	m.material_override = mat
	m.position = at
	node.add_child(m)

## Wall texture, `tiles` wide: WorldArt's own house front without its roof (the
## timber frame, windows, shutters, doors and plague crosses), one tile tall
static func _wall_material(tiles: int, doors: Array, stone: bool, seed_value: int) -> StandardMaterial3D:
	var W := tiles * WorldArt.TILE
	var H := WorldArt.TILE
	var shapes: Array = WorldArt._house(tiles, 1, 1, doors, stone, seed_value)
	shapes = shapes.filter(func(s): return s.z < 4.0)    # 4 and up: the roof
	var fs := Vector2i(W, H + CharacterArt.FEET_GAP)
	var drawn := CharacterArt.render(shapes, fs)
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color("#8f8984") if stone else Color("#dccca6"))
	img.blend_rect(drawn, Rect2i(0, 0, W, H), Vector2i.ZERO)
	return _textured(img)

## Roof texture: a slope's worth of thatch or slate, in WorldArt's patterns
static func _roof_material(tiles: int, depth: int, stone: bool) -> StandardMaterial3D:
	var W := tiles * WorldArt.TILE + 6
	var H := int(depth * WorldArt.TILE * 0.7) + 4
	var roof := WorldArt._m("#56606e", "cloth") if stone else WorldArt._m("#b48c4c", "hair")
	var shapes := [CharacterArt.box(-W / 2.0, -H, W / 2.0, 0, roof, 1.0, {"pattern": "slate" if stone else "thatch"})]
	var drawn := CharacterArt.render(shapes, Vector2i(W, H + CharacterArt.FEET_GAP))
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	img.fill(Color("#56606e") if stone else Color("#b48c4c"))
	img.blend_rect(drawn, Rect2i(1, 1, W - 2, H - 2), Vector2i(1, 1))
	return _textured(img)

static func _textured(img: Image) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return m

## A textured quad a-b-c-d (counter-clockwise seen from outside): a bottom left,
## b bottom right, c top right, d top left of the texture
static func _quad(node: Node3D, mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var v := [a, b, c, d]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[i])
		st.add_vertex(v[i])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	node.add_child(mi)

static func _tri(node: Node3D, mat: Material, a: Vector3, b: Vector3, c: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv(Vector2(0, 1))
	st.add_vertex(a)
	st.set_uv(Vector2(1, 1))
	st.add_vertex(b)
	st.set_uv(Vector2(0.5, 0.2))
	st.add_vertex(c)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	node.add_child(mi)

## A ring of trees round the map, thickening up the hills, so its edge doesn't stop at nothing
static func _edge_trees(root: Node3D, map, land: FastNoiseLite) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = map.w * 31 + map.h
	var spots: Array = []
	for x in range(-10, map.w + 10):
		for row in [-2.2, -3.6, -5.2, -7.0, -9.0]:
			if rng.randf() < 0.7:
				spots.append(Vector2(x + rng.randf_range(0.0, 0.9), row + rng.randf_range(-0.5, 0.8)))
	for y in range(-2, map.h + 3):
		for col in [-1.8, -3.2, -5.0, map.w + 1.8, map.w + 3.2, map.w + 5.0]:
			if rng.randf() < 0.6:
				spots.append(Vector2(col + rng.randf_range(-0.4, 0.4), y + rng.randf_range(0.0, 0.9)))
	var ink := _ink(0.035 / TREE_SCALE)
	for p in spots:
		var t := Stage3D.tree(rng, 0.35, ink)
		t.scale = Vector3.ONE * TREE_SCALE * rng.randf_range(0.85, 1.25)
		t.position = Vector3(p.x, hill_height(map, land, p.x, p.y) - 0.03, p.y)
		root.add_child(t)

## Ground height beyond the map: flat at the edge, rising into hills further out
static func hill_height(map, land: FastNoiseLite, x: float, z: float) -> float:
	var dx := maxf(maxf(-x, x - map.w), 0.0)
	var dz := maxf(maxf(-z, z - map.h), 0.0)
	var d := Vector2(dx, dz).length()
	var rise := smoothstep(0.8, 9.0, d)
	if z > map.h:
		rise *= 0.4   # lower in front, between the camera and the field
	return -0.02 + rise * (1.6 + 2.4 * (land.get_noise_2d(x, z) * 0.5 + 0.5)) + d * 0.08 * rise

## A faceted heightfield of hills round the map, in a few shades of grass
static func _hills(map, land: FastNoiseLite) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)   # flat-shaded facets
	var grass := Color(WorldArt.GRASS)
	var x0 := -40
	var z0 := -40
	var x1: int = map.w + 40
	var z1: int = map.h + 30
	var step := 1.0
	var tint := FastNoiseLite.new()
	tint.seed = land.seed + 7
	tint.frequency = 0.2
	for zi in range(z0, z1):
		for xi in range(x0, x1):
			var c := [Vector2(xi, zi), Vector2(xi + step, zi), Vector2(xi + step, zi + step), Vector2(xi, zi + step)]
			var v: Array = []
			for q in c:
				v.append(Vector3(q.x, hill_height(map, land, q.x, q.y), q.y))
			var col := grass.darkened(0.08 + 0.1 * (tint.get_noise_2d(xi, zi) * 0.5 + 0.5))
			var h: float = (v[0].y + v[2].y) * 0.5
			col = col.lerp(Color("#7d7f4a"), clampf(h / 6.0, 0.0, 0.35))
			st.set_color(col)
			for i in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(v[i])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := Stage3D._toon(Color.WHITE, true)
	m.vertex_color_is_srgb = true   # the colours above are sRGB, like everything else
	mi.material_override = m
	return mi

# --- Props --------------------------------------------------------------------

## A low-poly model for map tile `ch`, centred on its tile, or null if it has none
static func _prop(ch: String, x: int, y: int, rng: RandomNumberGenerator) -> Node3D:
	var ink := _ink(0.035)
	var seed_value := CharacterArt._h(x, y)
	match ch:
		"T":
			var t := Stage3D.tree(rng, 0.3, _ink(0.035 / TREE_SCALE))
			t.scale = Vector3.ONE * TREE_SCALE * rng.randf_range(0.9, 1.15)
			t.position = Vector3(rng.randf_range(-0.12, 0.12), -0.03, rng.randf_range(-0.1, 0.1))
			return t
		"C":
			return _cart(ink)
		"b":
			return _barrel(ink)
		"W":
			return _well(ink)
		"g":
			return _grave(ink, seed_value)
		"c":
			return _crates(ink, seed_value)
	return null

static func _mesh(parent: Node3D, mesh: Mesh, color: String, at: Vector3, rot := Vector3.ZERO, ink: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _prop_mat(color)
	if ink:
		mi.material_overlay = ink
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static var _prop_mats: Dictionary = {}
static var _inks: Dictionary = {}

## The figures' ink outline, thickened to read at the map camera's distance
## (the width is in the model's own units, so scaled-down models need more)
static func _ink(width: float) -> ShaderMaterial:
	if not _inks.has(width):
		var m := Figure3D._outline_mat().duplicate() as ShaderMaterial
		m.set_shader_parameter("width", width)
		_inks[width] = m
	return _inks[width]

static func _prop_mat(color: String) -> Material:
	if not _prop_mats.has(color):
		_prop_mats[color] = Stage3D._toon(Color(color))
	return _prop_mats[color]

static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

static func _cyl(r_top: float, r_bottom: float, h: float, sides := 8) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c

## The brigands' broken cart: its bed tipped onto a snapped axle, one wheel off in the mud
static func _cart(ink: Material) -> Node3D:
	var n := Node3D.new()
	n.rotation.y = deg_to_rad(-12)
	var wood := "#7a5838"
	var dark := "#4e3826"
	var tilt := Vector3(0, 0, deg_to_rad(14))
	_mesh(n, _box(Vector3(1.05, 0.07, 0.62)), wood, Vector3(-0.05, 0.3, 0), tilt, ink)          # bed
	_mesh(n, _box(Vector3(1.05, 0.22, 0.05)), wood, Vector3(-0.07, 0.4, 0.3), tilt, ink)        # sides
	_mesh(n, _box(Vector3(1.05, 0.22, 0.05)), wood, Vector3(-0.07, 0.4, -0.3), tilt, ink)
	_mesh(n, _box(Vector3(0.05, 0.22, 0.62)), wood, Vector3(-0.56, 0.28, 0), tilt, ink)         # tailboard
	_mesh(n, _cyl(0.24, 0.24, 0.05, 10), dark, Vector3(-0.25, 0.24, 0.36), Vector3(PI / 2, 0, 0), ink)   # standing wheel
	_mesh(n, _cyl(0.24, 0.24, 0.05, 10), dark, Vector3(0.62, 0.03, -0.35), Vector3.ZERO, ink)   # wheel in the mud
	_mesh(n, _box(Vector3(0.8, 0.04, 0.04)), dark, Vector3(0.78, 0.2, 0.18), Vector3(0, 0.1, deg_to_rad(-22)), ink)   # shafts
	_mesh(n, _box(Vector3(0.8, 0.04, 0.04)), dark, Vector3(0.78, 0.2, -0.18), Vector3(0, -0.1, deg_to_rad(-22)), ink)
	return n

static func _barrel(ink: Material) -> Node3D:
	var n := Node3D.new()
	_mesh(n, _cyl(0.22, 0.22, 0.6, 10), "#7c5634", Vector3(0, 0.3, 0), Vector3.ZERO, ink)
	_mesh(n, _cyl(0.235, 0.235, 0.06, 10), "#4c4c54", Vector3(0, 0.12, 0))
	_mesh(n, _cyl(0.235, 0.235, 0.06, 10), "#4c4c54", Vector3(0, 0.48, 0))
	return n

static func _well(ink: Material) -> Node3D:
	var n := Node3D.new()
	_mesh(n, _cyl(0.42, 0.45, 0.45, 9), "#8e8880", Vector3(0, 0.22, 0), Vector3.ZERO, ink)
	_mesh(n, _cyl(0.32, 0.32, 0.02, 9), "#111820", Vector3(0, 0.455, 0))
	for side in [-1.0, 1.0]:
		_mesh(n, _box(Vector3(0.07, 1.0, 0.07)), "#6a4a30", Vector3(side * 0.36, 0.7, 0), Vector3.ZERO, ink)
	_mesh(n, _cyl(0.035, 0.035, 0.8, 6), "#6a4a30", Vector3(0, 1.05, 0), Vector3(0, 0, PI / 2), ink)
	_mesh(n, _box(Vector3(0.14, 0.14, 0.14)), "#6a4a30", Vector3(0, 0.75, 0), Vector3.ZERO, ink)   # bucket
	_mesh(n, _cyl(0.0, 0.62, 0.45, 8), "#a8844a", Vector3(0, 1.38, 0), Vector3.ZERO, ink)        # thatch cap
	return n

static func _grave(ink: Material, seed_value: int) -> Node3D:
	var n := Node3D.new()
	n.rotation.y = deg_to_rad(float(seed_value % 21) - 10.0)
	var mound := SphereMesh.new()
	mound.radius = 0.34
	mound.height = 0.24
	mound.radial_segments = 8
	mound.rings = 3
	var m := _mesh(n, mound, "#5c4632", Vector3(0, 0.0, 0.05))
	m.scale = Vector3(0.8, 1, 1.25)
	_mesh(n, _box(Vector3(0.06, 0.62, 0.06)), "#7a6046", Vector3(0, 0.31, -0.25), Vector3.ZERO, ink)
	_mesh(n, _box(Vector3(0.34, 0.06, 0.06)), "#7a6046", Vector3(0, 0.47, -0.25), Vector3.ZERO, ink)
	return n

static func _crates(ink: Material, seed_value: int) -> Node3D:
	var n := Node3D.new()
	n.rotation.y = deg_to_rad(float(seed_value % 31) - 15.0)
	_mesh(n, _box(Vector3(0.42, 0.38, 0.42)), "#8a6a44", Vector3(-0.1, 0.19, 0.05), Vector3.ZERO, ink)
	_mesh(n, _box(Vector3(0.36, 0.32, 0.36)), "#7a5c3a", Vector3(0.22, 0.16, -0.12), Vector3(0, 0.4, 0), ink)
	if seed_value % 2 == 0:
		_mesh(n, _box(Vector3(0.32, 0.3, 0.32)), "#957350", Vector3(-0.06, 0.53, 0.02), Vector3(0, 0.25, 0), ink)
	return n
