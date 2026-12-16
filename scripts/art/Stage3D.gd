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
const GROUND := {"grass": Color("#5f7d3d"), "forest": Color("#46652f"), "road": Color("#94774f")}

## Build it. `look` is "grass", "road" or "forest"; `tint` the battle's night colour;
## `setting` what the battle's map holds (Scenery3D.setting_of), set behind the fight.
## Returns {"root": Node3D, "sun": DirectionalLight3D, "env": Environment}.
static func build(look: String, night: bool, tint: Color, setting: Dictionary = {}) -> Dictionary:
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
	sky_res.sky_material = sky_mat if night else _painted_sky()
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
	# Shade in the creases and where things meet the ground, and by day a thin haze
	# that the sunlight catches
	env.ssao_enabled = true
	env.ssao_radius = 0.8
	env.ssao_intensity = 1.6
	if not night:
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.006
		env.volumetric_fog_albedo = Color("#f4e6cc")
		env.volumetric_fog_anisotropy = 0.6
		env.volumetric_fog_length = 40.0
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
		sun.light_color = Color(1.0, 0.88, 0.7)    # a warm afternoon sun
		sun.light_energy = 1.45
		sun.light_volumetric_fog_energy = 1.5
	root.add_child(sun)
	sun.look_at_from_position(Vector3(-8, 10, 9), Vector3.ZERO)
	if night:
		_moon_and_stars(root, rng)

	# One shape for the land, so trees, stones and tufts stand on it
	var land := FastNoiseLite.new()
	land.seed = rng.randi()
	land.frequency = 0.06
	root.add_child(_ground(look, land, rng))
	Grass3D.plant(root, look, night, land, rng)
	_stones(root, land, rng)
	_trees(root, look, land, rng)
	Scenery3D.dress(root, look, night, setting, land, rng)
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
	st.set_smooth_group(0)             # smooth, rolling ground
	var step := 0.5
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
			for tri in [[a, b, c], [b, d, c]]:   # wound to face up
				for v in tri:
					st.set_color(_ground_color(v, look, base, grain))   # per vertex: soft edges
					st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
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
	c = c.lerp(Color("#7d8a4a"), clampf(at.y / 9.0, 0.0, 0.15))
	return c

# --- Scatter ------------------------------------------------------------------

static func _toon(color: Color, use_vertex: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = use_vertex
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	return m

static func _off_road(look: String, x: float, z: float) -> bool:
	return look != "road" or absf(z - road_z(x)) > 1.45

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
		var t := leafy_tree(rng, 0.4 if look == "forest" else 0.25)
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
	trunk.radial_segments = 10
	trunk.rings = 1
	_put(t, trunk, _tree_mats.trunk, Vector3(0, 0.8, 0), outline)
	if rng.randf() < pine_chance:
		for k in 3:
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 1.1 - k * 0.28
			cone.height = 1.3
			cone.radial_segments = 14
			cone.rings = 1
			_put(t, cone, _tree_mats.pine, Vector3(0, 1.5 + k * 0.75, 0), outline)
	else:
		for k in 3:
			var blob := SphereMesh.new()
			var r := rng.randf_range(0.75, 1.1)
			blob.radius = r
			blob.height = r * 1.8
			blob.radial_segments = 16
			blob.rings = 8
			var leaf: Array = _tree_mats.leaf
			_put(t, blob, leaf[rng.randi() % 3], Vector3(rng.randf_range(-0.5, 0.5), 2.2 + rng.randf_range(0.0, 0.7), rng.randf_range(-0.5, 0.5)), outline)
	return t

static var _tree_mats: Dictionary = {}
static var _sky_shader: Shader

## The day sky: deep blue overhead fading to a warm horizon, a soft glow round the
## sun, and drifting painted clouds lit warm on top and grey-blue beneath
static func _painted_sky() -> ShaderMaterial:
	if _sky_shader == null:
		_sky_shader = Shader.new()
		_sky_shader.code = """
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.30, 0.52, 0.80);
uniform vec3 horizon_color : source_color = vec3(0.93, 0.87, 0.74);
uniform vec3 ground_color : source_color = vec3(0.32, 0.40, 0.25);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.96, 0.88);
uniform vec3 cloud_shade : source_color = vec3(0.62, 0.66, 0.76);

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.03 + 17.0; a *= 0.5; }
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	if (d.y < 0.0) {
		COLOR = mix(horizon_color * 0.8, ground_color, smoothstep(0.0, 0.25, -d.y));
	} else {
		vec3 c = mix(horizon_color, top_color, pow(smoothstep(0.0, 0.6, d.y), 0.7));
		float sun = max(dot(d, LIGHT0_DIRECTION), 0.0);
		c += LIGHT0_COLOR * (pow(sun, 8.0) * 0.25 + pow(sun, 400.0) * 2.0);
		// Clouds on a dome: flattened toward the horizon, drifting slowly
		vec2 uv = d.xz / (d.y + 0.15) * 1.2 + vec2(TIME * 0.006, TIME * 0.002);
		float n = fbm(uv);
		float cover = smoothstep(0.5, 0.75, n);
		float lit = smoothstep(0.45, 0.85, fbm(uv + vec2(0.05, 0.03)));
		vec3 cloud = mix(cloud_light, cloud_shade, lit * 0.8);
		cloud += LIGHT0_COLOR * pow(sun, 6.0) * 0.3;
		c = mix(c, cloud, cover * smoothstep(0.0, 0.12, d.y) * 0.95);
		COLOR = c;
	}
}
"""
	var m := ShaderMaterial.new()
	m.shader = _sky_shader
	return m

## A close-up tree about 4 m tall, to stand beside the grass: a streaked trunk under a
## crown of hundreds of fluttering leaves (Foliage3D), or a pine of needle tiers
static func leafy_tree(rng: RandomNumberGenerator, pine_chance: float) -> Node3D:
	var t := Node3D.new()
	t.rotation.y = rng.randf() * TAU
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.09
	trunk.bottom_radius = 0.2
	trunk.height = 2.6
	trunk.radial_segments = 12
	trunk.rings = 2
	var mi := MeshInstance3D.new()
	mi.mesh = trunk
	mi.material_override = Foliage3D.bark()
	mi.position = Vector3(0, 1.3, 0)
	t.add_child(mi)
	var crown := MeshInstance3D.new()
	var v := rng.randi() % 3
	if rng.randf() < pine_chance:
		crown.mesh = Foliage3D.pine("pine_near", 0.22, 70.0, 11)
		crown.material_override = Foliage3D.material(Foliage3D.PINE.darkened(v * 0.06), 0.03)
	else:
		var shapes := [
			[[Vector3(0, 2.7, 0), 1.05], [Vector3(0.6, 2.35, 0.25), 0.8], [Vector3(-0.5, 3.2, -0.2), 0.75]],
			[[Vector3(0, 2.6, 0), 0.95], [Vector3(-0.65, 2.4, 0.3), 0.75], [Vector3(0.35, 3.3, 0.1), 0.7], [Vector3(0.5, 2.5, -0.5), 0.6]],
			[[Vector3(0, 2.9, 0), 1.15], [Vector3(0.2, 2.3, 0.6), 0.7]],
		]
		crown.mesh = Foliage3D.crown("broad_near_%d" % v, shapes[v], 0.15, 75.0, 20 + v)
		crown.material_override = Foliage3D.material(Foliage3D.BROAD.lerp([Color("#56783a"), Color("#3f6229"), Color("#4d7231")][v], 0.6))
	t.add_child(crown)
	return t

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
