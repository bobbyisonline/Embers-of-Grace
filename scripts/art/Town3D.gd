class_name Town3D
extends RefCounted

## Map3D's pieces for the exploration areas: the things the battle maps never needed.
##   Models for the rest of TileArt.LEGEND: milestone, covered wagon, market stall,
##   upturned boat, open grave, fence, thorn barricade, bridge parapet and paving,
##   town wall, great lantern; and indoors pews, altar, table, hearth.
##   Water: a sheet over the "~" tiles with a soft, wandering shore.
##   Interiors (maps walled with "w"): floor, walls cut low at the front so the camera
##   sees in, the furniture, candle- and firelight.
## Same hand as Map3D's props: Scenery3D's textured surfaces, bevelled boxes, inked edges,
## sized to the grid (a cell is a metre, the figures about 1.2 m).

const RUNS := "mvuHptahB"     # built once from the left end of a row of them
const WALL_H := 1.45          # the town wall
const ROOM_H := 1.6           # indoor walls
const ROOM_FRONT := 0.32      # the front wall, cut down so the room shows

## A model for tile `ch` at (x, y), centred on its tile, or null: none, or part of a
## run that its first tile builds
static func prop(ch: String, map, x: int, y: int, rng: RandomNumberGenerator) -> Node3D:
	var ink := Map3D._ink(0.012)
	var seed_value := CharacterArt._h(x, y)
	if RUNS.contains(ch):
		if map.at(x - 1, y) == ch:
			return null
		if ch == "H" and map.at(x, y + 1) == "H":
			return null      # a thick wall is built from its front row
	var run := 1
	while RUNS.contains(ch) and map.at(x + run, y) == ch:
		run += 1
	var n: Node3D = null
	match ch:
		"i": n = _milestone(ink)
		"v": n = _wagon(ink, run)
		"m": n = _stall(ink, run, seed_value)
		"u": n = _boat(ink, run)
		"o": n = _open_grave(ink, seed_value)
		"+": n = _fence(ink, map, x, y)
		"B": n = _barricade(ink, run, rng)
		"P": n = _parapet(ink, map, x, y)
		"s": n = _paving() if not _indoor(map) else null
		"L": n = _lantern(ink)
		"H":
			var deep := 1
			while map.at(x, y - deep) == "H":
				deep += 1
			n = _town_wall(ink, run, deep)
		"p": n = _pew(ink, run)
		"a": n = _altar(ink, run)
		"t": n = _table(ink, run)
		"h": n = _hearth(ink, run)
	if n != null and run > 1:
		n.position.x += (run - 1) / 2.0
	return n

static func _indoor(map) -> bool:
	for r in map.rows:
		if (r as String).contains("w"):
			return true
	return false

static func _m(parent: Node3D, mesh: Mesh, color: String, at: Vector3, rot := Vector3.ZERO, ink: Material = null, kind := "wood") -> MeshInstance3D:
	return Map3D._mesh(parent, mesh, color, at, rot, ink, kind)

static func _box(size: Vector3) -> Mesh:
	return Scenery3D._box(size)

static func _cyl(r_top: float, r_bottom: float, h: float, sides := 16) -> CylinderMesh:
	return Map3D._cyl(r_top, r_bottom, h, sides)

static func _glow(color: Color, energy := 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

# --- Out of doors -----------------------------------------------------------------

## A roadside milestone: a squared stone with a rounded head, a cut mark, moss at the foot
static func _milestone(ink: Material) -> Node3D:
	var n := Node3D.new()
	n.rotation = Vector3(0, 0.25, 0.04)
	var stone := "#8a857a"
	_m(n, _box(Vector3(0.26, 0.42, 0.16)), stone, Vector3(0, 0.21, 0), Vector3.ZERO, ink, "stone")
	_m(n, _cyl(0.13, 0.13, 0.16, 20), stone, Vector3(0, 0.42, 0), Vector3(PI / 2, 0, 0), ink, "stone")
	_m(n, _box(Vector3(0.12, 0.025, 0.01)), "#3e3a34", Vector3(0, 0.36, 0.081), Vector3.ZERO, null, "flat")
	_m(n, _box(Vector3(0.025, 0.1, 0.01)), "#3e3a34", Vector3(0, 0.3, 0.081), Vector3.ZERO, null, "flat")
	_m(n, Scenery3D._blob(0.09, 0.5, 10), "#55682f", Vector3(-0.1, 0.02, 0.07), Vector3.ZERO, null, "cloth")
	return n

## A covered wagon: a plank bed on four spoked wheels, canvas over hoops, the shafts down
static func _wagon(ink: Material, run: int) -> Node3D:
	var n := Node3D.new()
	var length := clampf(run * 0.9, 1.2, 1.8)
	var wood := "#7a5838"
	var dark := "#4a3524"
	_m(n, _box(Vector3(length, 0.07, 0.72)), wood, Vector3(0, 0.46, 0), Vector3.ZERO, ink, "planks")
	for side in [-1.0, 1.0]:
		_m(n, _box(Vector3(length, 0.2, 0.05)), wood, Vector3(0, 0.58, side * 0.36), Vector3.ZERO, ink, "planks")
		for end in [-1.0, 1.0]:
			_wheel(n, Vector3(end * (length / 2.0 - 0.28), 0.27, side * 0.43), dark, ink)
		_m(n, _box(Vector3(0.9, 0.045, 0.045)), dark, Vector3(length / 2.0 + 0.4, 0.2, side * 0.2), Vector3(0, 0, deg_to_rad(-18)), ink)
	_m(n, _box(Vector3(0.05, 0.2, 0.72)), wood, Vector3(-length / 2.0, 0.58, 0), Vector3.ZERO, ink, "planks")
	# The canvas: half a tube over the bed, the hoops showing at its ends
	var tilt := _cyl(0.4, 0.4, length - 0.1, 24)
	var cover := _m(n, tilt, "#e2d6ba", Vector3(0, 0.62, 0), Vector3(0, 0, PI / 2), ink, "cloth")
	cover.scale = Vector3(1, 1, 1.05)
	_m(n, _box(Vector3(length - 0.08, 0.2, 0.84)), "#e2d6ba", Vector3(0, 0.6, 0), Vector3.ZERO, null, "cloth")
	for end in [-1.0, 1.0]:
		_m(n, _cyl(0.415, 0.415, 0.04, 24), dark, Vector3(end * (length / 2.0 - 0.06), 0.62, 0), Vector3(0, 0, PI / 2), null, "wood")
	_m(n, Scenery3D._blob(0.13, 0.7, 12), "#b8a074", Vector3(-length / 2.0 - 0.18, 0.08, 0.2), Vector3.ZERO, null, "cloth")
	return n

static func _wheel(n: Node3D, at: Vector3, color: String, ink: Material) -> void:
	_m(n, _cyl(0.27, 0.27, 0.05, 28), color, at, Vector3(PI / 2, 0, 0), ink)
	_m(n, _cyl(0.2, 0.2, 0.06, 24), "#2e2218", at, Vector3(PI / 2, 0, 0), null, "flat")
	for k in 4:
		_m(n, _box(Vector3(0.4, 0.03, 0.03)), color, at, Vector3(0, 0, k * PI / 4), null)
	_m(n, _cyl(0.05, 0.05, 0.1, 12), color, at, Vector3(PI / 2, 0, 0), null)

## A market stall: a counter of goods under a striped awning on four posts
static func _stall(ink: Material, run: int, seed_value: int) -> Node3D:
	var n := Node3D.new()
	var w := run * 0.92
	var stripes: Array = [["#3d5a8c", "#e8e0cc"], ["#4f7a3a", "#e8e0cc"], ["#9a3a2e", "#e6d6b0"]][seed_value % 3]
	var wood := "#7a5838"
	_m(n, _box(Vector3(w, 0.52, 0.5)), wood, Vector3(0, 0.26, 0.05), Vector3.ZERO, ink, "planks")
	_m(n, _box(Vector3(w + 0.06, 0.05, 0.56)), "#8a6844", Vector3(0, 0.54, 0.05), Vector3.ZERO, ink, "planks")
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var h := 1.15 if sz < 0 else 1.0
			_m(n, _box(Vector3(0.05, h, 0.05)), "#5a4030", Vector3(sx * (w / 2.0 - 0.03), h / 2.0, sz * 0.3), Vector3.ZERO, ink)
	# The awning, sloping down to the front, in stripes
	var count := run * 4
	var sw := (w + 0.16) / count
	for k in count:
		var x := -w / 2.0 - 0.08 + sw * (k + 0.5)
		_m(n, _box(Vector3(sw, 0.025, 0.78)), stripes[k % 2], Vector3(x, 1.1, 0.02), Vector3(deg_to_rad(14), 0, 0), null, "cloth")
		_m(n, _box(Vector3(sw, 0.12, 0.02)), stripes[k % 2], Vector3(x, 0.96, 0.41), Vector3.ZERO, null, "cloth")
	# Goods: baskets of apples, cabbages, a cheese, bread
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var goods := ["#b83a2a", "#7a9a3a", "#d8b060", "#c8a050", "#6a8a2a"]
	var x := -w / 2.0 + 0.2
	while x < w / 2.0 - 0.1:
		var kind := rng.randi() % 3
		if kind == 0:
			_m(n, _cyl(0.13, 0.1, 0.1, 16), "#a88450", Vector3(x, 0.61, 0.05), Vector3.ZERO, ink, "thatch")
			for a in 5:
				_m(n, Scenery3D._blob(0.04, 0.9, 8), goods[rng.randi() % goods.size()], Vector3(x + rng.randf_range(-0.06, 0.06), 0.67, 0.05 + rng.randf_range(-0.06, 0.06)), Vector3.ZERO, null, "flat")
		elif kind == 1:
			for a in 3:
				_m(n, Scenery3D._blob(0.065, 0.85, 10), "#7a9a3a", Vector3(x + a * 0.08 - 0.08, 0.62, 0.02 + (a % 2) * 0.1), Vector3.ZERO, null, "cloth")
		else:
			_m(n, _cyl(0.1, 0.1, 0.08, 16), "#e0c070", Vector3(x, 0.6, 0.05), Vector3.ZERO, ink, "flat")
		x += 0.32
	_m(n, _box(Vector3(0.3, 0.26, 0.3)), "#8a6a44", Vector3(w / 2.0 + 0.2, 0.13, 0.25), Vector3(0, 0.3, 0), ink, "planks")
	return n

## A boat turned over on the bank, its keel up, an oar leaning on it
static func _boat(ink: Material, run: int) -> Node3D:
	var n := Node3D.new()
	n.rotation.y = 0.12
	var length := clampf(run * 0.85, 1.0, 1.8)
	var hull := SphereMesh.new()
	hull.radius = 0.5
	hull.height = 0.5
	hull.is_hemisphere = true
	hull.radial_segments = 28
	hull.rings = 10
	var h := _m(n, hull, "#5e4430", Vector3(0, 0.0, 0), Vector3.ZERO, ink, "planks")
	h.scale = Vector3(length, 0.62, 0.62)
	_m(n, _box(Vector3(length * 0.92, 0.04, 0.05)), "#4a3424", Vector3(0, 0.31, 0), Vector3.ZERO, null)
	_m(n, _box(Vector3(length * 0.98, 0.05, 0.64)), "#4a3424", Vector3(0, 0.02, 0), Vector3.ZERO, null)
	_m(n, _box(Vector3(1.1, 0.03, 0.05)), "#8a6a44", Vector3(0.1, 0.22, 0.38), Vector3(0.3, 0.2, deg_to_rad(18)), ink)
	_m(n, _box(Vector3(0.2, 0.02, 0.09)), "#8a6a44", Vector3(0.62, 0.05, 0.47), Vector3(0.3, 0.2, deg_to_rad(18)), null)
	return n

## A grave dug and waiting: the dark pit, the spoil heaped beside it, a spade in it
static func _open_grave(ink: Material, seed_value: int) -> Node3D:
	var n := Node3D.new()
	n.rotation.y = deg_to_rad(float(seed_value % 11) - 5.0)
	_m(n, _box(Vector3(0.42, 0.02, 0.78)), "#140e0a", Vector3(0, 0.005, 0), Vector3.ZERO, null, "flat")
	for sx in [-1.0, 1.0]:
		_m(n, _box(Vector3(0.05, 0.05, 0.84)), "#4a3626", Vector3(sx * 0.235, 0.02, 0), Vector3.ZERO, null, "cloth")
	var heap := _m(n, Scenery3D._blob(0.24, 0.45, 14), "#5c4632", Vector3(0.38, 0.0, -0.05), Vector3.ZERO, null, "cloth")
	heap.scale = Vector3(0.8, 1, 1.5)
	_m(n, _box(Vector3(0.03, 0.5, 0.03)), "#6a5038", Vector3(0.36, 0.3, 0.12), Vector3(0.2, 0, -0.25), ink)
	_m(n, _box(Vector3(0.13, 0.15, 0.015)), "#5a5a60", Vector3(0.3, 0.06, 0.13), Vector3(0.2, 0, -0.25), ink, "flat")
	return n

## A post-and-rail fence, the rails running on to the next fence tile east and south
static func _fence(ink: Material, map, x: int, y: int) -> Node3D:
	var n := Node3D.new()
	var wood := "#6a5038"
	var lean := float(CharacterArt._h(x, y) % 7 - 3) * 0.012
	_m(n, _box(Vector3(0.07, 0.62, 0.07)), wood, Vector3(0, 0.29, 0), Vector3(0, 0, lean), ink)
	_m(n, _box(Vector3(0.09, 0.03, 0.09)), "#5a4030", Vector3(0, 0.61, 0), Vector3.ZERO, null)
	for hgt in [0.22, 0.44]:
		if map.at(x + 1, y) == "+":
			_m(n, _box(Vector3(1.04, 0.045, 0.035)), wood, Vector3(0.5, hgt, 0), Vector3(0, 0, lean * 0.5), ink)
		if map.at(x, y + 1) == "+":
			_m(n, _box(Vector3(0.035, 0.045, 1.04)), wood, Vector3(0, hgt, 0.5), Vector3(lean * 0.5, 0, 0), ink)
	return n

## Thorn barricade across a road: crossed stakes, a pole along them, brambles heaped in
static func _barricade(ink: Material, run: int, rng: RandomNumberGenerator) -> Node3D:
	var n := Node3D.new()
	var w := float(run)
	var wood := "#6a5038"
	for k in run + 1:
		var x := -w / 2.0 + k * (w / run)
		for s in [-1.0, 1.0]:
			_m(n, _box(Vector3(0.05, 0.85, 0.05)), wood, Vector3(x, 0.32, 0), Vector3(s * 0.5, 0, 0), ink)
	_m(n, _cyl(0.04, 0.04, w + 0.2, 10), "#5a4030", Vector3(0, 0.42, 0), Vector3(0, 0, PI / 2), ink)
	var thorn := "#3a3424"
	for k in int(w * 6):
		var at := Vector3(rng.randf_range(-w / 2.0, w / 2.0), rng.randf_range(0.12, 0.42), rng.randf_range(-0.15, 0.15))
		var b := _m(n, Scenery3D._blob(rng.randf_range(0.1, 0.17), 0.7, 8), thorn, at, Vector3(0, rng.randf() * TAU, 0), null, "bark")
		b.scale = Vector3(1.4, 0.8, 1.0)
	for k in int(w * 5):
		var at := Vector3(rng.randf_range(-w / 2.0, w / 2.0), rng.randf_range(0.15, 0.5), rng.randf_range(-0.18, 0.18))
		_m(n, _box(Vector3(0.36, 0.012, 0.012)), "#4a3a28", at, Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU), null)
	return n

## A bridge parapet: a low wall of dressed stone with a coping, along the bridge
static func _parapet(ink: Material, map, x: int, y: int) -> Node3D:
	var n := Node3D.new()
	var along_z: bool = map.at(x, y - 1) == "P" or map.at(x, y + 1) == "P" or map.at(x, y - 1) == "L"
	var size := Vector3(0.26, 0.5, 1.0) if along_z else Vector3(1.0, 0.5, 0.26)
	var cap := Vector3(0.32, 0.07, 1.0) if along_z else Vector3(1.0, 0.07, 0.32)
	_m(n, _box(size), "#8e887c", Vector3(0, 0.25, 0), Vector3.ZERO, ink, "stone")
	_m(n, _box(cap), "#a29a8c", Vector3(0, 0.53, 0), Vector3.ZERO, null, "stone")
	# The bridge's side, down to the water
	_m(n, _box(size + Vector3(0.02, 0.6, 0.0)), "#77716a", Vector3(0, -0.3, 0), Vector3.ZERO, null, "stone")
	return n

## Flagstones out of doors (the bridge deck)
static func _paving() -> Node3D:
	var n := Node3D.new()
	var tones := ["#8a857c", "#7e7970", "#948e84"]
	for i in 2:
		for j in 2:
			_m(n, _box(Vector3(0.49, 0.08, 0.49)), tones[(i + j * 2) % 3], Vector3(-0.25 + i * 0.5, 0.02, -0.25 + j * 0.5), Vector3.ZERO, null, "stone")
	_m(n, _box(Vector3(1.0, 0.6, 1.0)), "#6a655e", Vector3(0, -0.33, 0), Vector3.ZERO, null, "stone")
	return n

## The great lantern at the bridgehead: a stone foot, an iron post, a glowing cage
static func _lantern(ink: Material) -> Node3D:
	var n := Node3D.new()
	_m(n, _box(Vector3(0.36, 0.3, 0.36)), "#8e887c", Vector3(0, 0.15, 0), Vector3.ZERO, ink, "stone")
	_m(n, _cyl(0.04, 0.05, 1.5, 12), "#2e2c2a", Vector3(0, 1.05, 0), Vector3.ZERO, ink, "flat")
	_m(n, _box(Vector3(0.36, 0.04, 0.04)), "#2e2c2a", Vector3(0.14, 1.72, 0), Vector3.ZERO, ink, "flat")
	var cage := Node3D.new()
	cage.position = Vector3(0.28, 1.56, 0)
	n.add_child(cage)
	var glass := MeshInstance3D.new()
	glass.mesh = _box(Vector3(0.18, 0.24, 0.18))
	glass.material_override = _glow(Color(1.0, 0.82, 0.5), 1.6)
	cage.add_child(glass)
	_m(cage, _cyl(0.0, 0.16, 0.1, 4), "#2e2c2a", Vector3(0, 0.17, 0), Vector3(0, PI / 4, 0), ink, "flat")
	_m(cage, _box(Vector3(0.22, 0.03, 0.22)), "#2e2c2a", Vector3(0, -0.13, 0), Vector3.ZERO, null, "flat")
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.75, 0.45)
	light.light_energy = 0.6
	light.omni_range = 2.5
	cage.add_child(light)
	return n

## The town wall: dressed stone, as deep as its rows, crenellated along the outer face
static func _town_wall(ink: Material, run: int, deep: int) -> Node3D:
	var n := Node3D.new()
	var w := float(run)
	var back := -(deep - 1) / 2.0
	_m(n, _box(Vector3(w, WALL_H, deep - 0.06)), "#9a9282", Vector3(0, WALL_H / 2.0, back), Vector3.ZERO, ink, "stone")
	_m(n, _box(Vector3(w + 0.04, 0.22, deep + 0.06)), "#7e776a", Vector3(0, 0.11, back), Vector3.ZERO, null, "stone")
	# The walk along the top, and the merlons on the outer (south) edge
	_m(n, _box(Vector3(w, 0.06, deep - 0.1)), "#8a8274", Vector3(0, WALL_H + 0.03, back), Vector3.ZERO, null, "stone")
	var count := maxi(1, int(round(w / 0.5)))
	var step := w / count
	for k in count:
		if k % 2 == 0:
			_m(n, _box(Vector3(step * 0.95, 0.28, 0.3)), "#a29a8a", Vector3(-w / 2.0 + step * (k + 0.5), WALL_H + 0.14, 0.32), Vector3.ZERO, ink, "stone")
	_m(n, _box(Vector3(w, 0.14, 0.12)), "#a29a8a", Vector3(0, WALL_H + 0.07, back - deep / 2.0 + 0.1), Vector3.ZERO, null, "stone")
	return n

## A crow: black body, head and beak, tail, thin legs (child 0 is the body, which pecks)
static func crow() -> Node3D:
	var n := Node3D.new()
	var body := Node3D.new()
	body.position = Vector3(0, 0.1, 0)
	n.add_child(body)
	var ink := Map3D._ink(0.006)
	var black := "#1c1c22"
	var b := _m(body, Scenery3D._blob(0.07, 0.85, 12), black, Vector3(0, 0.02, 0), Vector3.ZERO, ink, "cloth")
	b.scale = Vector3(1.5, 1, 0.9)
	_m(body, Scenery3D._blob(0.045, 1.0, 10), black, Vector3(0.1, 0.07, 0), Vector3.ZERO, ink, "cloth")
	_m(body, _cyl(0.0, 0.015, 0.06, 6), "#2a2a2e", Vector3(0.16, 0.06, 0), Vector3(0, 0, -PI / 2), null, "flat")
	_m(body, _box(Vector3(0.1, 0.01, 0.06)), black, Vector3(-0.13, 0.04, 0), Vector3(0, 0, 0.3), null, "cloth")
	_m(body, Scenery3D._blob(0.008, 1.0, 6), "#c8b070", Vector3(0.125, 0.085, 0.03), Vector3.ZERO, null, "flat")
	for s in [-1.0, 1.0]:
		_m(n, _box(Vector3(0.008, 0.07, 0.008)), "#2a2a2e", Vector3(0, 0.035, s * 0.025), Vector3.ZERO, null, "flat")
	return n

# --- Water ------------------------------------------------------------------------

static var _water_shader: Shader

## A sheet of water over the "~" tiles, running on past the map's edge where it meets
## it; its shore wanders between the tiles, dark in the deep, catching the sky
static func water(rows: Array) -> MeshInstance3D:
	var h := rows.size()
	var w: int = (rows[0] as String).length()
	var M := Map3D.MARGIN
	var img := Image.create(w + 2 * M, h + 2 * M, false, Image.FORMAT_L8)
	var any := false
	for y in range(-M, h + M):
		for x in range(-M, w + M):
			var r: String = rows[clampi(y, 0, h - 1)]
			var cx := clampi(x, 0, w - 1)
			if cx < r.length() and r[cx] == "~":
				img.set_pixel(x + M, y + M, Color(1, 1, 1))
				any = true
	if not any:
		return null
	# Blur it a little, so the deep is away from the shore
	var soft := img.duplicate() as Image
	soft.resize(soft.get_width() / 2, soft.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	soft.resize(img.get_width(), img.get_height(), Image.INTERPOLATE_BILINEAR)
	var pm := PlaneMesh.new()
	pm.size = Vector2(w + 2 * M, h + 2 * M)
	pm.subdivide_width = 0
	pm.subdivide_depth = 0
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.position = Vector3(w / 2.0, 0.035, h / 2.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _water_shader == null:
		_water_shader = Shader.new()
		_water_shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley;

uniform sampler2D shape : filter_linear, repeat_disable;
uniform sampler2D deep_map : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 origin;
uniform vec2 size;
uniform vec3 shallow : source_color = vec3(0.30, 0.42, 0.38);
uniform vec3 deep : source_color = vec3(0.10, 0.20, 0.25);
uniform vec3 sky : source_color = vec3(0.62, 0.70, 0.74);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	vec2 warp = vec2(texture(grain, p * 0.11).r, texture(grain, p * 0.11 + vec2(0.5)).r) - 0.5;
	vec2 uv = (p + warp * 0.7 - origin) / size;
	float edge = texture(shape, uv).r;
	float d = smoothstep(0.55, 1.0, texture(deep_map, uv).r);
	float a = smoothstep(0.42, 0.56, edge);
	if (a < 0.01) {
		discard;
	}
	// Ripples: two drifting layers of the grain, as a slope
	float t = TIME;
	vec2 q1 = p * 1.7 + vec2(t * 0.03, t * 0.018);
	vec2 q2 = p * 3.1 - vec2(t * 0.025, -t * 0.02);
	float e = 0.02;
	float h0 = texture(grain, q1).r + texture(grain, q2).r * 0.6;
	float hx = texture(grain, q1 + vec2(e, 0.0)).r + texture(grain, q2 + vec2(e, 0.0)).r * 0.6;
	float hz = texture(grain, q1 + vec2(0.0, e)).r + texture(grain, q2 + vec2(0.0, e)).r * 0.6;
	vec3 n = normalize(vec3(-(hx - h0) / e * 0.025, 1.0, -(hz - h0) / e * 0.025));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 col = mix(shallow, deep, d);
	col = mix(col, sky, fres * 0.55);
	// A pale lip where it laps the bank
	float lip = smoothstep(0.42, 0.5, edge) * (1.0 - smoothstep(0.5, 0.6, edge));
	col = mix(col, vec3(0.75, 0.78, 0.72), lip * 0.35);
	ALBEDO = col;
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	ALPHA = a * mix(0.82, 0.96, d);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _water_shader
	mat.set_shader_parameter("shape", ImageTexture.create_from_image(img))
	mat.set_shader_parameter("deep_map", ImageTexture.create_from_image(soft))
	var noise := NoiseTexture2D.new()
	noise.seamless = true
	noise.width = 256
	noise.height = 256
	noise.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.frequency = 0.02
	fn.fractal_octaves = 3
	noise.noise = fn
	mat.set_shader_parameter("grain", noise)
	mat.set_shader_parameter("origin", Vector2(-M, -M))
	mat.set_shader_parameter("size", Vector2(w + 2 * M, h + 2 * M))
	mi.material_override = mat
	return mi

# --- Indoors ----------------------------------------------------------------------

## A room: the map walled with "w". Returns as Map3D.build does, plus "indoor": true.
## A stone-flagged room is the chapel (stone walls, tall windows); a planked one a house
## (plaster between timbers, a small window).
static func interior(rows: Array, night: bool) -> Dictionary:
	var map := WorldArt._Map.new(rows)
	var root := Node3D.new()
	var chapel := "".join(rows).count("s") > "".join(rows).count("f")
	var rng := RandomNumberGenerator.new()
	rng.seed = map.w * 31 + map.h
	var ink := Map3D._ink(0.012)

	# Floor: flagstones or boards, one per tile (half-tile flags in the chapel)
	var flag := Scenery3D._box(Vector3(0.49, 0.06, 0.49))
	var board := Scenery3D._box(Vector3(1.0, 0.06, 0.24))
	var flags: Array = []
	var flag_cols: Array = []
	var boards: Array = []
	var board_cols: Array = []
	for y in map.h:
		for x in map.w:
			if map.at(x, y) == "w":
				continue
			var stone := map.under_at(x, y) == "s" or (map.under_at(x, y) != "f" and chapel)
			if stone:
				for i in 2:
					for j in 2:
						flags.append(Transform3D(Basis.IDENTITY, Vector3(x + 0.25 + i * 0.5, 0.0, y + 0.25 + j * 0.5)))
						flag_cols.append(Color(1, 1, 1).darkened(rng.randf_range(0.0, 0.18)))
			else:
				for j in 4:
					boards.append(Transform3D(Basis.IDENTITY, Vector3(x + 0.5 + (0.25 if (x + j) % 2 == 0 else -0.25) * 0.0, 0.0, y + 0.125 + j * 0.25)))
					board_cols.append(Color(1, 1, 1).darkened(rng.randf_range(0.0, 0.2)))
	_multi(root, flag, flags, flag_cols, Scenery3D._surface("stone", Color("#7a746a")))
	_multi(root, board, boards, board_cols, Scenery3D._surface("planks", Color("#7a5634")))

	# Walls
	var wall_mat := Scenery3D._surface("stone", Color("#8e877a")) if chapel else Scenery3D._surface("plaster", Color("#e4dac4"))
	var timber := Scenery3D._surface("wood", Color("#4e3826"))
	for y in map.h:
		for x in map.w:
			if map.at(x, y) != "w":
				continue
			var front := y == map.h - 1
			var hgt := ROOM_FRONT if front else ROOM_H
			Scenery3D._part(root, Scenery3D._box(Vector3(1.0, hgt, 1.0)), wall_mat, Vector3(x + 0.5, hgt / 2.0, y + 0.5))
			if not chapel and not front:
				# Timbers: a post at each tile, a beam along the top of the inner face
				var inward := Vector3.ZERO
				if map.at(x, y + 1) not in ["w", ""]:
					inward = Vector3(0, 0, 0.47)
				elif map.at(x + 1, y) not in ["w", ""]:
					inward = Vector3(0.47, 0, 0)
				elif map.at(x - 1, y) not in ["w", ""]:
					inward = Vector3(-0.47, 0, 0)
				if inward != Vector3.ZERO:
					var post := Vector3(0.1, hgt, 0.08) if inward.z != 0.0 else Vector3(0.08, hgt, 0.1)
					var beam := Vector3(1.0, 0.1, 0.08) if inward.z != 0.0 else Vector3(0.08, 0.1, 1.0)
					Scenery3D._part(root, Scenery3D._box(post), timber, Vector3(x + 0.5, hgt / 2.0, y + 0.5) + inward + (Vector3(-0.45, 0, 0) if inward.z != 0.0 else Vector3(0, 0, -0.45)))
					Scenery3D._part(root, Scenery3D._box(beam), timber, Vector3(x + 0.5, hgt - 0.05, y + 0.5) + inward)
					Scenery3D._part(root, Scenery3D._box(beam), timber, Vector3(x + 0.5, 0.06, y + 0.5) + inward)
			if front:
				Scenery3D._part(root, Scenery3D._box(Vector3(1.0, 0.06, 1.04)), timber if not chapel else wall_mat, Vector3(x + 0.5, hgt + 0.03, y + 0.5))
			elif not chapel:
				# The wall's top, where the camera sees it: the roof's dark underside
				Scenery3D._part(root, Scenery3D._box(Vector3(1.0, 0.04, 1.0)), Scenery3D._surface("wood", Color("#3a2a1e")), Vector3(x + 0.5, hgt + 0.02, y + 0.5))
	# Windows in the back wall
	var glass := _glow(Color(0.82, 0.88, 0.95) if chapel else Color(1.0, 0.92, 0.75), 0.9)
	var back := -1
	for y in map.h:
		if (rows[y] as String).contains("w") and not (rows[y] as String).replace("w", "").is_empty():
			back = y - 1
			break
	if back >= 0:
		var every := 3 if chapel else 5
		for x in range(2, map.w - 2, every):
			if map.at(x, back) != "w" or map.at(x, back + 1) in ["h", "a"]:
				continue
			var win := MeshInstance3D.new()
			win.mesh = Scenery3D._box(Vector3(0.28 if chapel else 0.4, 0.8 if chapel else 0.4, 0.02))
			win.material_override = glass
			win.position = Vector3(x + 0.5, 0.95 if chapel else 1.0, back + 1.005)
			root.add_child(win)
			if chapel:
				var arch := MeshInstance3D.new()
				arch.mesh = Map3D._cyl(0.14, 0.14, 0.02, 16)
				arch.material_override = glass
				arch.rotation.x = PI / 2
				arch.position = Vector3(x + 0.5, 1.35, back + 1.005)
				root.add_child(arch)
				# A soft fall of light from it
				var l := SpotLight3D.new()
				l.light_color = Color(0.85, 0.9, 1.0)
				l.light_energy = 1.2
				l.spot_range = 4.5
				l.spot_angle = 28.0
				l.position = Vector3(x + 0.5, 1.4, back + 1.2)
				l.rotation.x = -deg_to_rad(55)
				root.add_child(l)

	# The furniture
	for y in map.h:
		for x in map.w:
			var ch := map.at(x, y)
			var model := prop(ch, map, x, y, rng)
			if model == null and ch == "b":
				model = Map3D._barrel(ink)
			if model == null:
				continue
			model.position += Vector3(x + 0.5, 0.03, y + 0.5)
			root.add_child(model)
	return {"root": root, "occluders": [], "doors": [], "indoor": true}

static func _multi(root: Node3D, mesh: Mesh, transforms: Array, colors: Array, mat: Material) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var m := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
	m.vertex_color_use_as_albedo = true
	mmi.material_override = m
	root.add_child(mmi)

## A pew: a plank seat on two ends, a back rail behind
static func _pew(ink: Material, run: int) -> Node3D:
	var n := Node3D.new()
	var w := run * 0.98
	var wood := "#6a4a2e"
	_m(n, _box(Vector3(w, 0.06, 0.34)), wood, Vector3(0, 0.3, 0), Vector3.ZERO, ink, "planks")
	_m(n, _box(Vector3(w, 0.34, 0.05)), wood, Vector3(0, 0.5, 0.17), Vector3(deg_to_rad(-8), 0, 0), ink, "planks")
	for k in run + 1:
		var x := -w / 2.0 + 0.03 + k * (w - 0.06) / run
		_m(n, _box(Vector3(0.06, 0.62, 0.38)), "#5a3d26", Vector3(x, 0.31, 0.02), Vector3.ZERO, ink, "planks")
	return n

## The altar: stone, a white cloth, two candles burning and a cross between
static func _altar(ink: Material, run: int) -> Node3D:
	var n := Node3D.new()
	var w := run * 0.95
	_m(n, _box(Vector3(w, 0.66, 0.6)), "#a0988a", Vector3(0, 0.33, 0), Vector3.ZERO, ink, "stone")
	_m(n, _box(Vector3(w + 0.04, 0.04, 0.64)), "#ece6d6", Vector3(0, 0.68, 0), Vector3.ZERO, null, "cloth")
	_m(n, _box(Vector3(w * 0.4, 0.24, 0.02)), "#8a2a28", Vector3(0, 0.56, 0.32), Vector3.ZERO, null, "cloth")
	_m(n, _box(Vector3(0.04, 0.42, 0.04)), "#c8a050", Vector3(0, 0.91, -0.1), Vector3.ZERO, ink, "flat")
	_m(n, _box(Vector3(0.22, 0.04, 0.04)), "#c8a050", Vector3(0, 1.0, -0.1), Vector3.ZERO, ink, "flat")
	for sx in [-1.0, 1.0]:
		var at := Vector3(sx * (w / 2.0 - 0.25), 0.7, 0.0)
		_m(n, _cyl(0.03, 0.03, 0.2, 10), "#efe6cc", at + Vector3(0, 0.1, 0), Vector3.ZERO, null, "flat")
		var flame := MeshInstance3D.new()
		flame.mesh = Scenery3D._blob(0.022, 1.6, 8)
		flame.material_override = _glow(Color(1.0, 0.8, 0.4), 3.0)
		flame.position = at + Vector3(0, 0.23, 0)
		n.add_child(flame)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.72, 0.4)
		l.light_energy = 0.9
		l.omni_range = 3.2
		l.position = at + Vector3(0, 0.3, 0.1)
		n.add_child(l)
	return n

## A table with a bowl, a jug and a loaf, a bench along it
static func _table(ink: Material, run: int) -> Node3D:
	var n := Node3D.new()
	var w := run * 0.95
	var wood := "#6a4a2e"
	_m(n, _box(Vector3(w, 0.06, 0.62)), wood, Vector3(0, 0.5, 0), Vector3.ZERO, ink, "planks")
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_m(n, _box(Vector3(0.06, 0.48, 0.06)), "#5a3d26", Vector3(sx * (w / 2.0 - 0.06), 0.24, sz * 0.24), Vector3.ZERO, ink)
	_m(n, _box(Vector3(w * 0.9, 0.05, 0.24)), wood, Vector3(0, 0.28, 0.48), Vector3.ZERO, ink, "planks")
	for sx in [-1.0, 1.0]:
		_m(n, _box(Vector3(0.05, 0.26, 0.2)), "#5a3d26", Vector3(sx * w * 0.38, 0.13, 0.48), Vector3.ZERO, null)
	_m(n, _cyl(0.1, 0.07, 0.06, 16), "#8a6a44", Vector3(-w * 0.2, 0.56, 0.02), Vector3.ZERO, ink)
	_m(n, _cyl(0.05, 0.065, 0.16, 14), "#9a7a5a", Vector3(w * 0.15, 0.61, -0.08), Vector3.ZERO, ink, "stone")
	var loaf := _m(n, Scenery3D._blob(0.08, 0.6, 12), "#b8864a", Vector3(w * 0.32, 0.55, 0.06), Vector3.ZERO, null, "cloth")
	loaf.scale = Vector3(1.4, 1, 1)
	return n

## The hearth against the back wall: a stone fireplace, its breast up to the beams,
## a fire burning and its light
static func _hearth(ink: Material, run: int) -> Node3D:
	var n := Node3D.new()
	var w := run * 0.95
	var stone := "#8a8276"
	_m(n, _box(Vector3(w + 0.1, ROOM_H, 0.36)), stone, Vector3(0, ROOM_H / 2.0, -0.32), Vector3.ZERO, ink, "stone")
	_m(n, _box(Vector3(w + 0.2, 0.1, 0.5)), "#6a5038", Vector3(0, 0.82, -0.18), Vector3.ZERO, ink, "wood")
	for sx in [-1.0, 1.0]:
		_m(n, _box(Vector3(0.18, 0.78, 0.36)), stone, Vector3(sx * (w / 2.0 - 0.04), 0.39, -0.08), Vector3.ZERO, ink, "stone")
	_m(n, _box(Vector3(w - 0.3, 0.6, 0.04)), "#1a1410", Vector3(0, 0.36, -0.12), Vector3.ZERO, null, "flat")
	_m(n, _box(Vector3(w + 0.1, 0.06, 0.4)), "#6e675e", Vector3(0, 0.03, 0.1), Vector3.ZERO, null, "stone")
	for k in 3:
		_m(n, _cyl(0.04, 0.04, 0.42, 10), "#4a3424", Vector3(-0.08 + k * 0.08, 0.08, -0.02), Vector3(0, k * 0.7, PI / 2), null, "bark")
	for k in 4:
		var f := MeshInstance3D.new()
		f.mesh = Scenery3D._blob(0.07 - k * 0.012, 1.7, 8)
		f.material_override = _glow(Color(1.0, 0.55 + k * 0.1, 0.2), 3.5)
		f.position = Vector3(-0.1 + k * 0.07, 0.16 + (k % 2) * 0.05, -0.03)
		n.add_child(f)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.6, 0.32)
	l.light_energy = 1.8
	l.omni_range = 5.0
	l.shadow_enabled = true
	l.position = Vector3(0, 0.4, 0.35)
	n.add_child(l)
	var embers := CPUParticles3D.new()
	embers.amount = 10
	embers.lifetime = 1.6
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	embers.emission_box_extents = Vector3(0.15, 0.02, 0.05)
	embers.direction = Vector3.UP
	embers.spread = 15.0
	embers.gravity = Vector3(0, 0.15, 0)
	embers.initial_velocity_min = 0.1
	embers.initial_velocity_max = 0.25
	embers.scale_amount_min = 0.01
	embers.scale_amount_max = 0.02
	var dot := SphereMesh.new()
	dot.radius = 1.0
	dot.height = 2.0
	dot.material = _glow(Color(1.0, 0.6, 0.25), 4.0)
	embers.mesh = dot
	embers.position = Vector3(0, 0.2, -0.03)
	n.add_child(embers)
	return n
