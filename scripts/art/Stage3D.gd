class_name Stage3D
extends RefCounted

## The ground a 3D clash is fought on, built in code: a faceted low-poly field (grass,
## road or forest, from the defender's terrain) rising into hills, scattered tufts,
## stones and trees, a sky, haze and the light: a low sun by day, the moon by night.
##
## The fight runs along the X axis through the origin; the camera stands on the +Z
## side, so the far hills lie toward -Z. Units are metres.

const SKY_DAY := [Color("#5f7fa0"), Color("#d6c69c")]
const SKY_NIGHT := [Color("#06080f"), Color("#232b4c")]
const GROUND := {"grass": Color("#5f7d3d"), "forest": Color("#46652f"), "road": Color("#8a724f")}

## Build it. `look` is "grass", "road" or "forest"; `tint` the battle's night colour.
## Returns {"root": Node3D, "sun": DirectionalLight3D, "env": Environment}.
static func build(look: String, night: bool, tint: Color) -> Dictionary:
	var root := Node3D.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s_%s" % [look, night])
	var sky: Array = SKY_NIGHT if night else SKY_DAY

	# Sky, haze and ambient light
	var env := Environment.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = sky[0]
	sky_mat.sky_horizon_color = sky[1]
	sky_mat.ground_horizon_color = sky[1]
	sky_mat.ground_bottom_color = Color("#2c3a22") if not night else Color("#06080a")
	sky_mat.sun_angle_max = 2.0
	var sky_res := Sky.new()
	sky_res.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky_res
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5 if not night else 0.55
	env.ambient_light_sky_contribution = 0.6
	env.ambient_light_color = Color.WHITE if not night else tint
	env.fog_enabled = true
	env.fog_light_color = (sky[0] as Color).lerp(sky[1], 0.6) if not night else Color("#1a2038")
	env.fog_density = 0.0045 if not night else 0.03
	env.fog_sky_affect = 0.25
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.95 if not night else 1.25
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)

	# The sun from the upper left behind the camera; by night a pale moon
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	if night:
		sun.light_color = tint.lightened(0.25)
		sun.light_energy = 0.55
	else:
		sun.light_color = Color(1.0, 0.92, 0.78)
		sun.light_energy = 1.35
	root.add_child(sun)
	sun.look_at_from_position(Vector3(-8, 10, 9), Vector3.ZERO)
	if night:
		_moon_and_stars(root, rng)

	# One shape for the land, so trees, stones and tufts stand on it
	var land := FastNoiseLite.new()
	land.seed = rng.randi()
	land.frequency = 0.06
	root.add_child(_ground(look, land, rng))
	_tufts(root, look, land, rng)
	_stones(root, land, rng)
	_trees(root, look, land, rng)
	return {"root": root, "sun": sun, "env": env}

# --- Ground -------------------------------------------------------------------

## The road runs under the fight, bending a little
static func road_z(x: float) -> float:
	return 0.35 * sin(x * 0.17) - 0.15

static func height(x: float, z: float, noise: FastNoiseLite) -> float:
	var n := noise.get_noise_2d(x, z)
	var far := smoothstep(5.0, 30.0, -z)        # hills behind the fight
	var flank := smoothstep(11.0, 30.0, absf(x))
	var swell := 0.12 * n * smoothstep(1.5, 5.0, absf(z))
	return swell + far * (2.5 + 6.0 * (n * 0.5 + 0.5)) + flank * 2.5 * (n * 0.5 + 0.5)

static func _ground(look: String, noise: FastNoiseLite, rng: RandomNumberGenerator) -> MeshInstance3D:
	var grain := FastNoiseLite.new()
	grain.seed = rng.randi()
	grain.frequency = 0.35
	var base: Color = GROUND.forest if look == "forest" else GROUND.grass
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0xFFFFFFFF)    # flat: one facet per triangle
	var step := 0.8
	var x0 := -44.0
	var z0 := -48.0
	var nx := int(88.0 / step)
	var nz := int(62.0 / step)
	var p := func(i: int, k: int) -> Vector3:
		var x := x0 + i * step
		var z := z0 + k * step
		return Vector3(x, height(x, z, noise), z)
	for k in nz:
		for i in nx:
			var a: Vector3 = p.call(i, k)
			var b: Vector3 = p.call(i + 1, k)
			var c: Vector3 = p.call(i, k + 1)
			var d: Vector3 = p.call(i + 1, k + 1)
			for tri in [[a, c, b], [b, c, d]]:
				var mid: Vector3 = (tri[0] + tri[1] + tri[2]) / 3.0
				st.set_color(_ground_color(mid, look, base, grain))
				for v in tri:
					st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	mi.material_override = m
	return mi

static func _ground_color(at: Vector3, look: String, base: Color, grain: FastNoiseLite) -> Color:
	var c := base
	if look == "road":
		var off := absf(at.z - road_z(at.x))
		if off < 1.3 and at.z > -12.0:
			c = GROUND.road
			if absf(off - 0.55) < 0.12:
				c = c.darkened(0.18)   # wheel ruts
			elif off > 1.05:
				c = c.lerp(base, 0.5)  # grassy verge
	var n := grain.get_noise_2d(at.x, at.z)
	if n > 0.35:
		c = c.lightened(0.07)
	elif n < -0.35:
		c = c.darkened(0.1)
	# Hilltops a touch paler and drier
	c = c.lerp(Color("#8a8a5a"), clampf(at.y / 9.0, 0.0, 0.3))
	return c

# --- Scatter ------------------------------------------------------------------

static func _toon(color: Color, use_vertex: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = use_vertex
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	return m

static func _off_road(look: String, x: float, z: float) -> bool:
	return look != "road" or absf(z - road_z(x)) > 1.45

## Tufts of grass, thick near the fight and thinning out
static func _tufts(root: Node3D, look: String, land: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.045
	cone.height = 0.15
	cone.radial_segments = 4
	cone.rings = 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cone
	var spots: Array = []
	var base: Color = GROUND.forest if look == "forest" else GROUND.grass
	for i in 1400:
		var x := rng.randf_range(-16.0, 16.0)
		var z := rng.randf_range(-12.0, 2.5)
		if _off_road(look, x, z):
			spots.append(Vector3(x, height(x, z, land) + 0.06, z))
	mm.instance_count = spots.size()
	for i in spots.size():
		var tf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.6, 1.2)), spots[i])
		mm.set_instance_transform(i, tf)
		mm.set_instance_color(i, base.darkened(rng.randf_range(0.05, 0.35)).lerp(Color("#8a8a4a"), rng.randf() * 0.2))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _toon(Color.WHITE, true)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)

static func _stones(root: Node3D, land: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	var mat := _toon(Color("#6e6c64"))
	for i in 7:
		var m := SphereMesh.new()
		var r := rng.randf_range(0.1, 0.25)
		m.radius = r
		m.height = r * 1.2
		m.radial_segments = 6
		m.rings = 3
		var mi := MeshInstance3D.new()
		mi.mesh = m
		mi.material_override = mat
		var x := rng.randf_range(-9.0, 9.0)
		var z := rng.randf_range(-7.0, 3.5)
		if absf(z) < 1.6:
			z += 3.0 * signf(z + 0.01)
		mi.position = Vector3(x, height(x, z, land), z)
		mi.rotation.y = rng.randf() * TAU
		root.add_child(mi)

## Trees: a forest closes in on every side; open ground has a few far copses
static func _trees(root: Node3D, look: String, noise: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	var spots: Array = []
	if look == "forest":
		for i in 70:
			var x := rng.randf_range(-26.0, 26.0)
			var z := rng.randf_range(-22.0, -4.5)
			spots.append(Vector2(x, z))
		for i in 14:
			var side := -1.0 if i % 2 == 0 else 1.0
			spots.append(Vector2(side * rng.randf_range(7.5, 14.0), rng.randf_range(-4.0, 4.0)))
	else:
		for c in 5:
			var centre := Vector2(rng.randf_range(-24.0, 24.0), rng.randf_range(-26.0, -11.0))
			for i in rng.randi_range(3, 7):
				spots.append(centre + Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.0, 2.0)))
		for i in 3:
			spots.append(Vector2(rng.randf_range(8.0, 14.0) * (-1.0 if i % 2 == 0 else 1.0), rng.randf_range(-6.0, -3.0)))
	for s in spots:
		var x: float = s.x
		var z: float = s.y
		if not _off_road(look, x, z):
			continue
		var t := tree(rng, 0.4 if look == "forest" else 0.25)
		t.position = Vector3(x, height(x, z, noise) - 0.05, z)
		t.scale = Vector3.ONE * rng.randf_range(0.8, 1.4)
		root.add_child(t)

## One low-poly tree about 3.5 m tall: a pine of stacked cones (pine_chance of the
## time) or a broadleaf of faceted blobs. Shared with Map3D, which scales it down.
static func tree(rng: RandomNumberGenerator, pine_chance: float, outline: Material = null) -> Node3D:
	if _tree_mats.is_empty():
		_tree_mats = {
			"trunk": _toon(Color("#4a3424")),
			"leaf": [_toon(Color("#3f5f2c")), _toon(Color("#4d6e33")), _toon(Color("#35512a"))],
			"pine": _toon(Color("#2f4a2e")),
		}
	var t := Node3D.new()
	t.rotation.y = rng.randf() * TAU
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.1
	trunk.bottom_radius = 0.17
	trunk.height = 1.6
	trunk.radial_segments = 6
	trunk.rings = 1
	_put(t, trunk, _tree_mats.trunk, Vector3(0, 0.8, 0), outline)
	if rng.randf() < pine_chance:
		for k in 3:
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 1.1 - k * 0.28
			cone.height = 1.3
			cone.radial_segments = 7
			cone.rings = 1
			_put(t, cone, _tree_mats.pine, Vector3(0, 1.5 + k * 0.75, 0), outline)
	else:
		for k in 3:
			var blob := SphereMesh.new()
			var r := rng.randf_range(0.75, 1.1)
			blob.radius = r
			blob.height = r * 1.8
			blob.radial_segments = 7
			blob.rings = 4
			var leaf: Array = _tree_mats.leaf
			_put(t, blob, leaf[rng.randi() % 3], Vector3(rng.randf_range(-0.5, 0.5), 2.2 + rng.randf_range(0.0, 0.7), rng.randf_range(-0.5, 0.5)), outline)
	return t

static var _tree_mats: Dictionary = {}

static func _put(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, outline: Material = null) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	if outline:
		mi.material_overlay = outline
	mi.position = at
	parent.add_child(mi)

## A moon over the far hills (upper right, as the 2D scene has it) and a scatter of stars
static func _moon_and_stars(root: Node3D, rng: RandomNumberGenerator) -> void:
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color("#e8e2c8")
	glow.disable_fog = true
	var moon := SphereMesh.new()
	moon.radius = 4.0
	moon.height = 8.0
	_put(root, moon, glow, Vector3(70, 48, -150))
	var star_mat := glow.duplicate() as StandardMaterial3D
	star_mat.albedo_color = Color(1, 1, 0.92)
	var dot := SphereMesh.new()
	dot.radius = 0.35
	dot.height = 0.7
	dot.radial_segments = 4
	dot.rings = 2
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = dot
	mm.instance_count = 160
	for i in 160:
		var dir := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.18, 0.8), -rng.randf_range(0.6, 1.0)).normalized()
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * rng.randf_range(0.5, 1.2)), dir * 170.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = star_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)
