class_name Scenery3D
extends RefCounted

## What fills out a 3D close-up's stage beyond the ground (Stage3D): woods on the far
## hills, bushes, flowers, a fence, stumps and a fallen log, butterflies and
## birds by day and fireflies by night, smoke from the cottage chimneys; and what the battle's own map holds, set behind the fighters:
## the village's cottages with lit windows, its well and graves, the broken cart on
## the road. Built in the same frame as Stage3D: the fight runs along X through the
## origin, the camera on the +Z side, the far hills toward -Z. Metres.

const KEEP_OUT := Rect2(-4.0, -1.8, 8.0, 3.6)   # x/z round the fight: nothing stands here
const PROP_SCALE := 1.6                          # Map3D's props, made for the grid, to life size

const RES := 1024                                # surface textures, pixels square
## How deep each surface's relief is (NoiseTexture2D.bump_strength)
const RELIEF := {"plaster": 3.0, "stone": 9.0, "thatch": 10.0, "wood": 6.0, "planks": 7.0,
	"bark": 10.0, "rings": 3.0, "cloth": 2.5}

static var _flier_shader: Shader
static var _surfaces: Dictionary = {}
static var _puff_tex: Texture2D

## What the battle's map has that the close-up should show (from its JSON rows)
static func setting_of(rows: Array) -> Dictionary:
	var text := "".join(PackedStringArray(rows))
	var houses := 0
	for ch in WorldArt.BUILDING:
		houses += text.count(ch)
	return {
		"village": houses > 0,
		"graves": text.contains("g") or text.contains("o"),
		"cart": text.contains("C"),
		"well": text.contains("W"),
		"barrels": text.contains("b") or text.contains("c"),
		"lanterns": text.contains("L"),
	}

static func dress(root: Node3D, look: String, night: bool, setting: Dictionary,
		land: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	_far_woods(root, look, land, rng)
	_bushes(root, look, land, rng)
	if look != "forest":
		_flowers(root, look, land, rng, night)
	_stumps_and_log(root, look, land, rng)
	if setting.get("village", false):
		_village(root, land, rng, night, setting)
	else:
		_fence(root, look, land, rng)
	if setting.get("cart", false):
		_cart_scene(root, land)
	if night:
		_fireflies(root)
	else:
		_butterflies(root, look, land, rng)
		_birds(root, rng)

# --- Helpers ------------------------------------------------------------------

static func _clear(look: String, x: float, z: float, margin := 0.0) -> bool:
	if KEEP_OUT.grow(margin).has_point(Vector2(x, z)):
		return false
	return Stage3D._off_road(look, x, z)

static func _at(land: FastNoiseLite, x: float, z: float) -> Vector3:
	return Vector3(x, Stage3D.height(x, z, land), z)

static var _boxes: Dictionary = {}

## A box with its edges and corners chamfered, so they catch the light as a thin bright
## line the way worked wood and dressed stone do, rather than meeting razor-sharp.
## Flat-shaded; no UVs (the surfaces are triplanar). Cached by size.
static func _box(size: Vector3) -> Mesh:
	var key := "%.4f_%.4f_%.4f" % [size.x, size.y, size.z]
	if _boxes.has(key):
		return _boxes[key]
	var e := size / 2.0
	var b := clampf(minf(size.x, minf(size.y, size.z)) * 0.2, 0.002, 0.025)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The point of face `axis` nearest the corner with signs s (that face's inset corner)
	var fv := func(axis: int, s: Vector3) -> Vector3:
		var p := Vector3(s.x * (e.x - b), s.y * (e.y - b), s.z * (e.z - b))
		p[axis] = s[axis] * e[axis]
		return p
	var signs: Array = []
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				signs.append(Vector3(sx, sy, sz))
	# Faces
	for axis in 3:
		for s in [-1.0, 1.0]:
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var q: Array = []
			for c in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
				var sg := Vector3.ZERO
				sg[axis] = s
				sg[u] = c[0]
				sg[v] = c[1]
				q.append(fv.call(axis, sg))
			_out_tri(st, q[0], q[1], q[2])
			_out_tri(st, q[0], q[2], q[3])
	# Edges: a strip between the two faces either side, along the third axis
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for su in [-1.0, 1.0]:
			for sv in [-1.0, 1.0]:
				var lo := Vector3.ZERO
				lo[axis] = -1.0
				lo[u] = su
				lo[v] = sv
				var hi := lo
				hi[axis] = 1.0
				var a: Vector3 = fv.call(u, lo)
				var b2: Vector3 = fv.call(v, lo)
				var c: Vector3 = fv.call(v, hi)
				var d: Vector3 = fv.call(u, hi)
				_out_tri(st, a, b2, c)
				_out_tri(st, a, c, d)
	# Corners
	for s in signs:
		_out_tri(st, fv.call(0, s), fv.call(1, s), fv.call(2, s))
	var mesh := st.commit()
	_boxes[key] = mesh
	return mesh

## A triangle of a convex shape round the origin, wound to face outward (Godot's front
## faces run clockwise as seen), flat-shaded
static func _out_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.dot(a + b + c) > 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = -n.normalized()
	for p in [a, b, c]:
		st.set_normal(n)
		st.add_vertex(p)

static func _part(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi

## A multimesh of `mesh` at `transforms`, each tinted by `colors`
static func _many(root: Node3D, mesh: Mesh, transforms: Array, colors: Array, shadows := true) -> void:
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
	var m := Stage3D._toon(Color.WHITE, true)
	m.vertex_color_is_srgb = true
	mmi.material_override = m
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)

## Several primitive meshes merged into one (for multimeshes)
static func _merge(parts: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		st.append_from(p[0], 0, p[1])
	return st.commit()

static func _cone(r: float, h: float, sides := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c

static func _blob(r: float, squash := 0.9, sides := 14) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 * squash
	s.radial_segments = sides
	s.rings = maxi(4, sides / 2)
	return s

# --- Woods, bushes, flowers ----------------------------------------------------

## Woods in clumps over the far hills and down the flanks: hundreds of trees, so
## they're multimeshes, one per part
static func _far_woods(root: Node3D, look: String, land: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	var clump := FastNoiseLite.new()
	clump.seed = rng.randi()
	clump.frequency = 0.07
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.1
	trunk.bottom_radius = 0.17
	trunk.height = 1.6
	trunk.radial_segments = 5
	trunk.rings = 1
	var pine := Foliage3D.pine("pine_far", 0.42, 16.0, 31)
	var crown := Foliage3D.crown("broad_far", [[Vector3(0, 2.4, 0), 1.0], [Vector3(0.55, 2.1, 0.2), 0.8],
		[Vector3(-0.4, 2.85, -0.2), 0.75]], 0.36, 14.0, 32)
	var trunks: Array = []
	var pines: Array = []
	var crowns: Array = []
	var pine_c: Array = []
	var crown_c: Array = []
	var dense := 0.15 if look == "forest" else 0.3
	for i in 900:
		var x := rng.randf_range(-48.0, 48.0)
		var z := rng.randf_range(-46.0, -11.0)
		if i % 3 == 0:
			# Down the flanks, beyond the edges of the shot
			x = (1.0 if i % 2 == 0 else -1.0) * rng.randf_range(12.0, 30.0)
			z = rng.randf_range(-12.0, 0.0)
		if clump.get_noise_2d(x, z) < dense - 0.3 * smoothstep(-11.0, -40.0, z):
			continue
		if not Stage3D._off_road(look, x, z):
			continue
		var s := rng.randf_range(0.8, 1.5)
		var tf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), _at(land, x, z) - Vector3(0, 0.05, 0))
		trunks.append(tf)
		if rng.randf() < 0.4:
			pines.append(tf)
			pine_c.append(Color.WHITE.darkened(rng.randf_range(0.0, 0.25)))
		else:
			crowns.append(tf)
			crown_c.append([Color(1, 1, 1), Color(1.1, 1.05, 0.9), Color(0.85, 0.9, 0.85), Color(1.15, 1.08, 0.8)][rng.randi() % 4].darkened(rng.randf_range(0.0, 0.15)))
	var bark: Array = []
	for t in trunks:
		bark.append(Color("#4a3424"))
	_many(root, trunk_at(trunk), trunks, bark)
	_leafy(root, pine, pines, pine_c, Foliage3D.material(Foliage3D.PINE, 0.02))
	_leafy(root, crown, crowns, crown_c, Foliage3D.material(Foliage3D.BROAD, 0.03))

## Many copies of a Foliage3D mesh, each tinted by its colour (carried as custom data)
static func _leafy(root: Node3D, mesh: Mesh, transforms: Array, tints: Array, mat: Material, shadows := false) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		var c: Color = tints[i]
		mm.set_instance_custom_data(i, Color(c.r, c.g, c.b, 1.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)

static func trunk_at(trunk: CylinderMesh) -> ArrayMesh:
	return _merge([[trunk, Transform3D(Basis.IDENTITY, Vector3(0, 0.8, 0))]])

## Bushes in a loose ring round the fight, thicker toward the back
static func _bushes(root: Node3D, look: String, land: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	var bush := Foliage3D.crown("bush", [[Vector3(0, 0.26, 0), 0.42], [Vector3(0.34, 0.2, 0.1), 0.32],
		[Vector3(-0.3, 0.19, -0.08), 0.3]], 0.09, 110.0, 41)
	var tfs: Array = []
	var cols: Array = []
	for i in 60:
		var x := rng.randf_range(-16.0, 16.0)
		var z := rng.randf_range(-12.0, 3.0)
		if z > 1.5 and x > -7.0 and x < 3.0:
			continue          # not between the camera and the fighters
		if z > -7.0 and absf(x - 2.0) < 6.0:
			continue          # nor just behind them, where they'd be lost against it
		if not _clear(look, x, z, 0.6):
			continue
		var s := rng.randf_range(0.7, 1.5)
		tfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.1), s)), _at(land, x, z) - Vector3(0, 0.04, 0)))
		cols.append(Color(1, 1, 1).darkened(rng.randf_range(0.0, 0.25)).lerp(Color(0.8, 1.0, 0.75), rng.randf() * 0.5))
	_leafy(root, bush, tfs, cols, Foliage3D.material(Foliage3D.BUSH if look != "forest" else Foliage3D.BUSH.darkened(0.15), 0.025), true)

## Wildflowers standing up through the grass near the fight, in patches: white,
## yellow, violet, the odd red, each on a stem
static func _flowers(root: Node3D, look: String, land: FastNoiseLite, rng: RandomNumberGenerator, night: bool) -> void:
	var head := _merge([
		[_blob(0.035, 0.6, 6), Transform3D(Basis.IDENTITY, Vector3(0, 0, 0))],
		[_blob(0.018, 1.0, 6), Transform3D(Basis.IDENTITY, Vector3(0, 0.012, 0))],
	])
	var stem := _box(Vector3(0.008, 1.0, 0.008))
	var heads: Array = []
	var head_c: Array = []
	var stems: Array = []
	var stem_c: Array = []
	var palette := [Color("#f4f0e4"), Color("#f0cc48"), Color("#a684d4"), Color("#e0604c"), Color("#f4f0e4"), Color("#f0a8c0")]
	var patch := FastNoiseLite.new()
	patch.seed = rng.randi()
	patch.frequency = 0.22
	for i in 2600:
		var x := rng.randf_range(-15.0, 15.0)
		var z := rng.randf_range(-11.0, 3.0)
		if patch.get_noise_2d(x, z) < 0.05 or not _clear(look, x, z):
			continue
		var h := rng.randf_range(0.3, 0.55)
		var g := _at(land, x, z)
		stems.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1, h, 1)), g + Vector3(0, h / 2.0, 0)))
		stem_c.append(Color("#4a6a2c"))
		heads.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), g + Vector3(0, h, 0)))
		var c: Color = palette[rng.randi() % palette.size()]
		head_c.append(c.darkened(0.45) if night else c)
	_many(root, stem, stems, stem_c, false)
	_many(root, head, heads, head_c, false)

static func _stumps_and_log(root: Node3D, look: String, land: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	var bark := _surface("bark", Color("#5a4030"))
	var cut := _surface("rings", Color("#b08a5a"))
	var placed := 0
	while placed < 3:
		var x := rng.randf_range(-11.0, 11.0)
		var z := rng.randf_range(-8.0, -3.0)
		if not _clear(look, x, z, 1.0):
			continue
		var stump := CylinderMesh.new()
		stump.top_radius = 0.22
		stump.bottom_radius = 0.3
		stump.height = 0.35
		stump.radial_segments = 7
		var n := Node3D.new()
		n.position = _at(land, x, z)
		_part(n, stump, bark, Vector3(0, 0.15, 0))
		var top := CylinderMesh.new()
		top.top_radius = 0.2
		top.bottom_radius = 0.2
		top.height = 0.02
		top.radial_segments = 7
		_part(n, top, cut, Vector3(0, 0.33, 0))
		root.add_child(n)
		placed += 1
	# A fallen log, off to one side
	for attempt in 20:
		var x := rng.randf_range(4.5, 10.0) * (1.0 if rng.randf() < 0.5 else -1.0)
		var z := rng.randf_range(-6.0, -2.5)
		if not _clear(look, x, z, 1.2):
			continue
		var log_m := CylinderMesh.new()
		log_m.top_radius = 0.18
		log_m.bottom_radius = 0.22
		log_m.height = 2.4
		log_m.radial_segments = 7
		var n := Node3D.new()
		n.position = _at(land, x, z)
		n.rotation.y = rng.randf_range(-0.6, 0.6)
		_part(n, log_m, bark, Vector3(0, 0.17, 0), Vector3(0, 0, PI / 2.0))
		root.add_child(n)
		break

## A field fence along the back of the fight (beyond the road, if there is one):
## posts and two rails, with a gap or two and the odd post leaning
static func _fence(root: Node3D, look: String, land: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	if look == "forest":
		return
	var wood := _surface("wood", Color("#6a5038"))
	var post := _box(Vector3(0.1, 1.0, 0.1))
	var x := -16.0
	var gap_at := rng.randi_range(3, 8)
	var i := 0
	var prev := Vector3.INF
	while x < 16.0:
		var z := (Stage3D.road_z(x) - 4.0) if look == "road" else (-7.5 + 0.3 * sin(x * 0.3))
		var p := _at(land, x, z)
		var lean := rng.randf_range(-0.05, 0.05) + (0.3 if rng.randf() < 0.08 else 0.0)
		_part(root, post, wood, p + Vector3(0, 0.45, 0), Vector3(0, 0, lean))
		if prev != Vector3.INF and i != gap_at:
			var mid := (prev + p) / 2.0
			var span := prev.distance_to(p)
			var yaw := atan2(-(p.z - prev.z), p.x - prev.x)
			for h in [0.38, 0.72]:
				_part(root, _box(Vector3(span + 0.1, 0.06, 0.05)), wood, mid + Vector3(0, h, 0), Vector3(0, yaw, rng.randf_range(-0.03, 0.03)))
		prev = p
		x += rng.randf_range(1.6, 2.0)
		i += 1

## Fluffy low-poly clouds over the far hills
## Fireflies drifting low over the field
static func _fireflies(root: Node3D) -> void:
	var p := CPUParticles3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.025
	dot.height = 0.05
	dot.radial_segments = 4
	dot.rings = 2
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("#e8f08a")
	m.emission_enabled = true
	m.emission = Color("#d8f060")
	m.emission_energy_multiplier = 3.0
	m.disable_fog = true
	dot.material = m
	p.mesh = dot
	p.amount = 60
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(12.0, 0.8, 6.0)
	p.position = Vector3(1.0, 1.0, -5.0)
	p.direction = Vector3(0, 1, 0)
	p.spread = 180.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.25
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.3, Color(1, 1, 1, 1))
	fade.add_point(0.7, Color(1, 1, 1, 1))
	p.color_ramp = fade
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(p)

# --- Surfaces -------------------------------------------------------------------

## A material with some texture to it, so walls, roofs and wood aren't flat colour
## beside the grass. Mapped in world space (triplanar), so hand-built meshes need no
## UVs. kind: plaster, stone, thatch, wood, planks, bark, rings, cloth.
static func _surface(kind: String, base: Color) -> StandardMaterial3D:
	var key := "%s_%s" % [kind, base.to_html()]
	if _surfaces.has(key):
		return _surfaces[key]
	var look := _surface_textures(kind)
	var m := StandardMaterial3D.new()
	m.albedo_texture = look.tex
	m.albedo_color = base.lightened(look.light)
	m.normal_enabled = true
	m.normal_texture = look.bump
	m.uv1_triplanar = true
	m.uv1_scale = look.scale
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_surfaces[key] = m
	return m

static var _surface_looks: Dictionary = {}

## One grey texture and one relief map per kind of surface, shared by every colour of
## it (the colour tints the grey): {tex, bump, scale, light}
static func _surface_textures(kind: String) -> Dictionary:
	if _surface_looks.has(kind):
		return _surface_looks[kind]
	var noise := FastNoiseLite.new()
	noise.seed = hash(kind)
	var scale := Vector3.ONE
	var dark := 0.18                  # how far the darkest grain falls below the colour
	var light := 0.08                 # and the lightest rises above it
	match kind:
		"plaster":
			noise.frequency = 0.02
			noise.fractal_octaves = 4
			dark = 0.1
			light = 0.04
			scale = Vector3.ONE * 0.5
		"stone":
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.frequency = 0.05
			noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
			dark = 0.45
			light = 0.1
			scale = Vector3.ONE * 0.9
		"thatch":
			noise.frequency = 0.06
			noise.fractal_octaves = 3
			dark = 0.35
			light = 0.12
			scale = Vector3(5.0, 0.35, 0.35)      # fine across, long down the slope
		"wood", "bark", "planks":
			noise.frequency = 0.05
			noise.fractal_octaves = 3
			dark = 0.3
			light = 0.1
			scale = Vector3(0.5, 4.0, 0.5) if kind != "planks" else Vector3(3.0, 0.3, 3.0)
		"rings":
			noise.frequency = 0.15
			scale = Vector3(2.0, 2.0, 2.0)
		"cloth":
			noise.frequency = 0.3
			dark = 0.1
			light = 0.05
			scale = Vector3.ONE * 2.0
	# At four times the old size, the features kept the same size and two more octaves
	# of fine grain, so surfaces stay crisp up close and at the map's distance
	noise.frequency /= RES / 256.0
	noise.fractal_octaves += 2
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE.darkened((dark + light) / (1.0 + light)))
	ramp.set_color(1, Color.WHITE)
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = RES
	tex.height = RES
	tex.seamless = true
	tex.color_ramp = ramp
	# Relief from the same noise: the grain of plaster, the streaks of thatch and wood,
	# the joints between stones catch the light rather than lying flat
	var bump := NoiseTexture2D.new()
	bump.noise = noise
	bump.width = RES
	bump.height = RES
	bump.seamless = true
	bump.as_normal_map = true
	bump.bump_strength = RELIEF.get(kind, 4.0)
	var look := {"tex": tex, "bump": bump, "scale": scale, "light": light}
	_surface_looks[kind] = look
	return look

# --- Critters and smoke ---------------------------------------------------------

## Butterflies over the field by day, each wandering its own loop near the flowers
static func _butterflies(root: Node3D, look: String, land: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	if look == "forest":
		return
	var wing := PackedVector2Array([Vector2(0.0, 0.02), Vector2(0.05, 0.06), Vector2(0.085, 0.02),
		Vector2(0.07, -0.025), Vector2(0.035, -0.055), Vector2(0.0, -0.03)])
	var spots: Array = []
	var colors := [Color("#f4f0e2"), Color("#f2d24a"), Color("#e88a32"), Color("#a8c8f0"), Color("#f0f0f0")]
	var tries := 0
	while spots.size() < 16 and tries < 200:
		tries += 1
		var x := rng.randf_range(-13.0, 13.0)
		var z := rng.randf_range(-9.0, 2.5)
		if not _clear(look, x, z, 1.2):
			continue
		var at := _at(land, x, z) + Vector3(0, rng.randf_range(0.45, 1.0), 0)
		spots.append([Transform3D(Basis.IDENTITY, at), colors[rng.randi() % colors.size()], rng])
	_fliers(root, wing, spots, {"flap_speed": 15.0, "flap_amp": 1.1, "radius": 1.4, "speed": 0.55, "bob": 0.3})

## A few birds wheeling high over the far hills by day
static func _birds(root: Node3D, rng: RandomNumberGenerator) -> void:
	var wing := PackedVector2Array([Vector2(0.0, 0.07), Vector2(0.12, 0.03), Vector2(0.26, -0.03),
		Vector2(0.1, -0.03), Vector2(0.0, -0.08)])
	var spots: Array = []
	for i in 6:
		var at := Vector3(rng.randf_range(-16.0, 20.0), rng.randf_range(9.0, 14.0), rng.randf_range(-34.0, -22.0))
		spots.append([Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1.6), at), Color("#3a3430"), rng])
	_fliers(root, wing, spots, {"flap_speed": 6.0, "flap_amp": 0.7, "radius": 6.0, "speed": 0.22, "bob": 0.6})

## Winged things in one multimesh: each a pair of `wing` outlines (x out from the
## body, y along it), flapped and flown round its own loop by the shader
static func _fliers(root: Node3D, wing: PackedVector2Array, spots: Array, params: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		for i in range(1, wing.size() - 1):
			for k in [0, i, i + 1]:
				var p: Vector2 = wing[k]
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(side * p.x, 0.0, -p.y))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = spots.size()
	for i in spots.size():
		var r: RandomNumberGenerator = spots[i][2]
		mm.set_instance_transform(i, spots[i][0])
		mm.set_instance_color(i, spots[i][1])
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), 0, 0))
	if _flier_shader == null:
		_flier_shader = Shader.new()
		_flier_shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled, shadows_disabled;

uniform float flap_speed = 15.0;
uniform float flap_amp = 1.0;
uniform float radius = 1.4;
uniform float speed = 0.5;
uniform float bob = 0.3;

varying vec3 tint;

void vertex() {
	float ph = INSTANCE_CUSTOM.x * 6.2831;
	float pace = 0.7 + INSTANCE_CUSTOM.y * 0.6;
	float t = TIME * speed * pace + ph;
	// Flap: each wing turns about the body
	float a = sin(TIME * flap_speed * pace + ph * 7.0) * flap_amp;
	float side = sign(VERTEX.x);
	float out_ = abs(VERTEX.x);
	vec3 v = vec3(side * out_ * cos(a), out_ * sin(a), VERTEX.z);
	// Wander a looping path, facing the way it goes
	float dir = INSTANCE_CUSTOM.y > 0.5 ? 1.0 : -1.0;
	float u = t * dir;
	vec3 off = vec3(sin(u) * radius, sin(t * 2.3) * bob, sin(u * 0.5 + 1.0) * cos(u) * radius * 0.6);
	vec2 vel = vec2(cos(u) * radius,
		radius * 0.6 * (0.5 * cos(u * 0.5 + 1.0) * cos(u) - sin(u * 0.5 + 1.0) * sin(u))) * dir;
	float yaw = atan(vel.x, vel.y);
	v = vec3(v.x * cos(yaw) + v.z * sin(yaw), v.y, -v.x * sin(yaw) + v.z * cos(yaw));
	VERTEX = v + off;
	tint = COLOR.rgb;
}

void fragment() {
	ALBEDO = tint;
	BACKLIGHT = tint * 0.4;
	ROUGHNESS = 1.0;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _flier_shader
	for k in params:
		m.set_shader_parameter(k, params[k])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader moves them away from their spots: keep them from being culled
	mmi.custom_aabb = AABB(Vector3(-60, -10, -60), Vector3(120, 40, 120))
	root.add_child(mmi)

## Smoke curling up from a chimney top and drifting downwind
static func _smoke(at: Vector3, night: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var puff := QuadMesh.new()
	puff.size = Vector2.ONE * 0.55
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _puff_texture()
	m.albedo_color = Color("#7a7c84") if night else Color("#d8d6d0")
	m.disable_receive_shadows = true
	puff.material = m
	p.mesh = puff
	p.amount = 16
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.position = at
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.1
	p.direction = Vector3.UP
	p.spread = 8.0
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 0.5
	p.gravity = Vector3(0.14, 0.02, 0.03)
	p.damping_min = 0.02
	p.damping_max = 0.05
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 2.6))
	p.scale_amount_curve = grow
	p.angle_min = -180.0
	p.angle_max = 180.0
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 0.45 if not night else 0.35))
	p.color_ramp = fade
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

## A soft round puff, opaque in the middle
static func _puff_texture() -> Texture2D:
	if _puff_tex == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.6))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 64
		t.height = 64
		_puff_tex = t
	return _puff_tex

# --- The battle's own place ----------------------------------------------------

## The village: cottages across the middle distance, their windows and doors lit by
## night; its well and graves nearer, a lantern or two
static func _village(root: Node3D, land: FastNoiseLite, rng: RandomNumberGenerator, night: bool, setting: Dictionary) -> void:
	var spots := [Vector3(-13.0, 0, -13.0), Vector3(-6.5, 0, -16.5), Vector3(1.0, 0, -12.5),
		Vector3(8.0, 0, -15.5), Vector3(15.0, 0, -12.0), Vector3(-19.0, 0, -18.0), Vector3(21.0, 0, -19.0)]
	for i in spots.size():
		var at: Vector3 = spots[i] + Vector3(rng.randf_range(-1.0, 1.0), 0, rng.randf_range(-1.0, 1.0))
		var lit := night and rng.randf() < 0.75
		var house := _cottage(rng, lit, i % 3 == 2)
		house.position = _at(land, at.x, at.z) - Vector3(0, 0.1, 0)
		house.rotation.y = rng.randf_range(-0.3, 0.3)
		root.add_child(house)
	var ink := Map3D._ink(0.007 / PROP_SCALE)
	if setting.get("well", false):
		var well := Map3D._well(ink)
		well.scale = Vector3.ONE * PROP_SCALE
		well.position = _at(land, -2.5, -8.5)   # left of the fighters, from the camera
		root.add_child(well)
	if setting.get("graves", false):
		for g in 5:
			var grave := Map3D._grave(ink, g * 7 + 3)
			grave.scale = Vector3.ONE * PROP_SCALE
			grave.position = _at(land, -9.0 + g * 1.4 + rng.randf_range(-0.2, 0.2), -4.6 + rng.randf_range(-0.4, 0.4))
			root.add_child(grave)
	if setting.get("barrels", false):
		for b in 2:
			var barrel := Map3D._barrel(ink)
			barrel.scale = Vector3.ONE * PROP_SCALE
			barrel.position = _at(land, -4.8 + b * 0.75, -9.8 + b * 0.3)
			root.add_child(barrel)
	# A low wall of fence round the graves and along the lane
	var wood := _surface("wood", Color("#5a4434"))
	for k in 8:
		var x := -10.5 + k * 1.5
		_part(root, _box(Vector3(0.09, 0.8, 0.09)), wood, _at(land, x, -6.2) + Vector3(0, 0.35, 0))
		if k < 7:
			_part(root, _box(Vector3(1.55, 0.06, 0.05)), wood, _at(land, x + 0.75, -6.2) + Vector3(0, 0.55, 0))
	if night and setting.get("lanterns", true):
		for x in [-3.6, 9.5]:
			_lantern(root, _at(land, x, -7.5))

## A timber-framed cottage, about 4 m wide: plaster or stone walls, a steep thatch
## roof, a chimney, a door and two windows on the side facing the camera
static func _cottage(rng: RandomNumberGenerator, lit: bool, stone: bool) -> Node3D:
	var n := Node3D.new()
	var w := rng.randf_range(3.6, 5.0)
	var d := rng.randf_range(2.8, 3.4)
	var h := rng.randf_range(2.0, 2.4)
	var wall := _surface("stone", Color("#8e8880")) if stone else _surface("plaster", [Color("#cbb995"), Color("#c2ad86"), Color("#d2c3a0")][rng.randi() % 3])
	var timber := _surface("wood", Color("#4a3426"))
	var thatch := _surface("thatch", [Color("#8a6a3a"), Color("#7d6236"), Color("#94743e")][rng.randi() % 3])
	_part(n, _box(Vector3(w, h, d)), wall, Vector3(0, h / 2.0, 0))
	if not stone:
		for x in [-w / 2.0, w / 2.0]:
			for z in [-d / 2.0, d / 2.0]:
				_part(n, _box(Vector3(0.16, h, 0.16)), timber, Vector3(x, h / 2.0, z))
		_part(n, _box(Vector3(w + 0.05, 0.13, d + 0.05)), timber, Vector3(0, h * 0.55, 0))
		_part(n, _box(Vector3(0.12, h * 0.55, 0.05)), timber, Vector3(-w * 0.25, h * 0.27, d / 2.0 + 0.01), Vector3(0, 0, 0.6))
	# The roof: two slopes and the gables
	var rise := rng.randf_range(1.6, 2.1)
	var eave := 0.3
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := w / 2.0 + eave
	var hd := d / 2.0 + eave
	var top := h + rise
	var ridge_a := Vector3(-hw, top, 0)
	var ridge_b := Vector3(hw, top, 0)
	var front_a := Vector3(-hw, h - 0.15, hd)
	var front_b := Vector3(hw, h - 0.15, hd)
	var back_a := Vector3(-hw, h - 0.15, -hd)
	var back_b := Vector3(hw, h - 0.15, -hd)
	for tri in [[ridge_a, front_b, front_a], [ridge_a, ridge_b, front_b], [ridge_b, back_a, back_b], [ridge_b, ridge_a, back_a]]:
		for v in tri:
			st.add_vertex(v)
	st.generate_normals()
	var roof := MeshInstance3D.new()
	roof.mesh = st.commit()
	roof.material_override = thatch
	n.add_child(roof)
	# A rolled ridge along the top, and a stone footing under the walls
	_part(n, _box(Vector3(hw * 2.0 + 0.1, 0.24, 0.42)), thatch, Vector3(0, top - 0.04, 0), Vector3(PI / 4.0, 0, 0))
	_part(n, _box(Vector3(w + 0.14, 0.3, d + 0.14)), _surface("stone", Color("#8a8478")), Vector3(0, 0.1, 0))
	# Thickness under the roof so the eaves don't read as paper from below
	var und := thatch.duplicate() as StandardMaterial3D
	und.cull_mode = BaseMaterial3D.CULL_FRONT
	und.albedo_color = (thatch.albedo_color as Color).darkened(0.4)
	var under := MeshInstance3D.new()
	under.mesh = roof.mesh
	under.material_override = und
	n.add_child(under)
	var gable := SurfaceTool.new()
	gable.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var x: float = side * w / 2.0
		var tri := [Vector3(x, h, d / 2.0), Vector3(x, top - 0.25, 0), Vector3(x, h, -d / 2.0)]
		if side > 0:
			tri.reverse()
		for v in tri:
			gable.add_vertex(v)
	gable.generate_normals()
	var gm := MeshInstance3D.new()
	gm.mesh = gable.commit()
	gm.material_override = wall
	n.add_child(gm)
	# Chimney, most of them smoking
	_part(n, _box(Vector3(0.45, 1.4, 0.45)), _surface("stone", Color("#6e5a4a")), Vector3(w * 0.28, top - 0.2, -0.4))
	if lit or rng.randf() < 0.6:
		n.add_child(_smoke(Vector3(w * 0.28, top + 0.6, -0.4), lit))
	# Door and windows, facing the camera
	var door_x := rng.randf_range(-w * 0.2, w * 0.2)
	_part(n, _box(Vector3(0.8, 1.45, 0.08)), _surface("planks", Color("#4a3624")), Vector3(door_x, 0.72, d / 2.0 + 0.03))
	var glass := StandardMaterial3D.new()
	if lit:
		glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glass.albedo_color = Color("#ffc060")
		glass.emission_enabled = true
		glass.emission = Color("#ffa040")
		glass.emission_energy_multiplier = 2.5
	else:
		glass = Stage3D._toon(Color("#2a2420"))
	for x in [door_x - 1.25, door_x + 1.25]:
		if absf(x) < w / 2.0 - 0.35:
			_part(n, _box(Vector3(0.6, 0.55, 0.08)), glass, Vector3(x, 1.25, d / 2.0 + 0.03))
			_part(n, _box(Vector3(0.75, 0.08, 0.12)), timber, Vector3(x, 0.94, d / 2.0 + 0.05))
	if lit:
		var l := OmniLight3D.new()
		l.light_color = Color("#ffa850")
		l.light_energy = 1.4
		l.omni_range = 5.0
		l.position = Vector3(door_x, 1.4, d / 2.0 + 0.8)
		n.add_child(l)
	return n

static func _lantern(root: Node3D, at: Vector3) -> void:
	var wood := _surface("wood", Color("#3e2e22"))
	_part(root, _box(Vector3(0.1, 1.9, 0.1)), wood, at + Vector3(0, 0.95, 0))
	_part(root, _box(Vector3(0.5, 0.07, 0.07)), wood, at + Vector3(0.2, 1.85, 0))
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("#ffd080")
	glow.emission_enabled = true
	glow.emission = Color("#ffb050")
	glow.emission_energy_multiplier = 3.0
	_part(root, _box(Vector3(0.18, 0.24, 0.18)), glow, at + Vector3(0.38, 1.66, 0))
	var l := OmniLight3D.new()
	l.light_color = Color("#ffb060")
	l.light_energy = 1.2
	l.omni_range = 4.5
	l.position = at + Vector3(0.38, 1.6, 0.1)
	root.add_child(l)

## The brigands' broken cart by the roadside, its load spilled
static func _cart_scene(root: Node3D, land: FastNoiseLite) -> void:
	var ink := Map3D._ink(0.007 / PROP_SCALE)
	var cart := Map3D._cart(ink)
	cart.scale = Vector3.ONE * PROP_SCALE
	# Off to the right of the shot: from the camera, behind the fighters is straight up the middle
	cart.position = _at(land, 9.5, -4.5)
	cart.rotation.y = 0.5
	root.add_child(cart)
	var barrel := Map3D._barrel(ink)
	barrel.scale = Vector3.ONE * PROP_SCALE
	barrel.position = _at(land, 11.4, -3.4) + Vector3(0, 0.35, 0)
	barrel.rotation = Vector3(PI / 2.0, 0.4, 0)    # rolled off, on its side
	root.add_child(barrel)
	var crates := Map3D._crates(ink, 4)
	crates.scale = Vector3.ONE * PROP_SCALE
	crates.position = _at(land, 8.0, -6.6)
	root.add_child(crates)
	# Grain spilled in the mud
	var sack := _surface("cloth", Color("#b8a074"))
	for k in 3:
		_part(root, _blob(0.22, 0.6), sack, _at(land, 10.4 + k * 0.35, -3.2 - k * 0.2) + Vector3(0, 0.08, 0))
