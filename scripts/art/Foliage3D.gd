class_name Foliage3D
extends RefCounted

## Leafy crowns for the 3D close-ups' trees and bushes, to stand beside Grass3D's
## blades: each crown is a dark inner volume clothed in hundreds of small leaves,
## shaded light on top and dark beneath and inside, fluttering in the same wind as
## the grass. Pines are tiers of drooping needle clumps. Meshes are built once per
## kind and shared (trees vary by scale, turn and tint). Metres, Y up.

const BROAD := Color("#4b7030")
const PINE := Color("#2c4a2c")
const BUSH := Color("#41672b")

static var _shader: Shader
static var _cache: Dictionary = {}
static var _bark: StandardMaterial3D

## A broadleaf crown of `clusters` ([centre, radius] pairs). `size` is a leaf's length;
## `density` leaves per square metre of cluster surface.
static func crown(key: String, clusters: Array, size: float, density: float, seed_: int) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var simple := size > 0.25        # far away: diamonds of two triangles are plenty
	for cl in clusters:
		var c: Vector3 = cl[0]
		var r: float = cl[1]
		_ball(st, c, r * 0.82, 0.42)
		var n := int(4.0 * PI * r * r * density)
		for i in n:
			var d := _dir(rng)
			if d.y < -0.6 and rng.randf() < 0.6:
				d.y = -d.y * 0.5       # fewer leaves on the underside
				d = d.normalized()
			var at := c + d * r * rng.randf_range(0.78, 1.06)
			var top := d.y * 0.5 + 0.5
			var shade := lerpf(0.55, 1.15, top) * rng.randf_range(0.85, 1.12)
			var normal := (d + Vector3.UP * 0.35).normalized()
			# Leaves point roughly outward and down, each turned its own way
			var along := (d * 0.6 + _dir(rng) * 0.7 + Vector3.DOWN * 0.3).normalized()
			_leaf(st, at, along, size * rng.randf_range(0.8, 1.2), size * 0.55, normal, shade, simple, rng)
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh

## A pine of `tiers` drooping tiers of needle clumps on a dark core, about 4 m tall
static func pine(key: String, size: float, density: float, seed_: int) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var simple := size > 0.3
	var tiers := 4
	for k in tiers:
		var radius := 1.15 - k * 0.24
		var apex := Vector3(0, 1.95 + k * 0.62 + 0.9, 0)
		var height := 1.05
		_cone(st, apex - Vector3(0, 0.1, 0), radius * 0.8, height * 0.9, 0.38)
		var n := int(PI * radius * sqrt(radius * radius + height * height) * density)
		for i in n:
			var a := rng.randf() * TAU
			var t := sqrt(rng.randf_range(0.04, 1.0))   # even over the cone's surface
			var out := Vector3(cos(a), 0, sin(a))
			var at := apex + (out * radius + Vector3.DOWN * height) * t
			at += out * rng.randf_range(-0.05, 0.08)
			var along := (out * 0.8 + Vector3.DOWN * rng.randf_range(0.25, 0.7) + _dir(rng) * 0.25).normalized()
			var normal := (out + Vector3.UP * 0.8).normalized()
			var shade := lerpf(0.6, 1.1, t * 0.5 + float(k) / tiers * 0.5) * rng.randf_range(0.85, 1.1)
			_leaf(st, at, along, size * rng.randf_range(0.9, 1.3), size * 0.32, normal, shade, simple, rng)
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh

## The leaves' material: `base` the leaf colour, swaying `wind` metres at the top
static func material(base: Color, wind := 0.05) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform vec3 leaf_color : source_color = vec3(0.29, 0.44, 0.19);
uniform float wind = 0.05;
uniform vec2 wind_dir = vec2(0.9, 0.35);

varying float shade;
varying vec3 tint;

void vertex() {
	shade = COLOR.r;
	tint = INSTANCE_CUSTOM.a > 0.0 ? INSTANCE_CUSTOM.rgb : vec3(1.0);
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 root = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float high = clamp(VERTEX.y / 4.0, 0.0, 1.0);
	// The whole crown leans in the gusts; each leaf flutters on its own
	float wave = dot(root.xz, wind_dir) * 0.45 - TIME * 1.7;
	float gust = sin(wave) * 0.55 + sin(wave * 0.37 + 1.3) * 0.45 + 0.4;
	vec3 push = vec3(wind_dir.x, 0.0, wind_dir.y) * gust * wind * high;
	push += vec3(sin(TIME * 5.3 + world.x * 9.0 + world.y * 7.0),
		sin(TIME * 4.1 + world.z * 8.0) * 0.6,
		cos(TIME * 4.7 + world.y * 9.0)) * wind * 0.22 * step(0.5, COLOR.g);
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
}

void fragment() {
	ALBEDO = leaf_color * tint * shade;
	BACKLIGHT = leaf_color * 0.35;
	ROUGHNESS = 1.0;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("leaf_color", base)
	m.set_shader_parameter("wind", wind)
	return m

## Bark: brown with vertical streaks
static func bark() -> StandardMaterial3D:
	if _bark == null:
		var noise := FastNoiseLite.new()
		noise.frequency = 0.08
		noise.fractal_octaves = 3
		var tex := NoiseTexture2D.new()
		tex.noise = noise
		tex.width = 128
		tex.height = 128
		tex.seamless = true
		var ramp := Gradient.new()
		ramp.set_color(0, Color("#2e2016"))
		ramp.set_color(1, Color("#6a5038"))
		tex.color_ramp = ramp
		_bark = StandardMaterial3D.new()
		_bark.albedo_texture = tex
		_bark.uv1_scale = Vector3(3.0, 0.35, 1.0)    # stretched up the trunk into streaks
		_bark.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
		_bark.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		_bark.roughness = 1.0
		_bark.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _bark

# --- Pieces -------------------------------------------------------------------

static func _dir(rng: RandomNumberGenerator) -> Vector3:
	var z := rng.randf_range(-1.0, 1.0)
	var a := rng.randf() * TAU
	var s := sqrt(1.0 - z * z)
	return Vector3(s * cos(a), z, s * sin(a))

## One leaf from `at` along `along`: a pointed oval (or a diamond when `simple`).
## COLOR.r carries its shade; COLOR.g = 1 marks it as a leaf that flutters.
static func _leaf(st: SurfaceTool, at: Vector3, along: Vector3, length: float, width: float,
		normal: Vector3, shade: float, simple: bool, rng: RandomNumberGenerator) -> void:
	var side := along.cross(_dir(rng)).normalized()
	if side.length_squared() < 0.01:
		side = along.cross(Vector3.RIGHT).normalized()
	var u := along * length
	var v := side * width * 0.5
	var col := Color(shade, 1.0, 0.0)
	var pts: Array
	if simple:
		pts = [at, at + u * 0.45 + v, at + u, at + u * 0.45 - v]
		_tri(st, pts[0], pts[1], pts[2], normal, col)
		_tri(st, pts[0], pts[2], pts[3], normal, col)
	else:
		pts = [at, at + u * 0.25 + v * 0.85, at + u * 0.6 + v, at + u, at + u * 0.6 - v, at + u * 0.25 - v * 0.85]
		for i in range(1, 5):
			_tri(st, pts[0], pts[i], pts[i + 1], normal, col)

static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, col: Color) -> void:
	for p in [a, b, c]:
		st.set_normal(n)
		st.set_color(col)
		st.add_vertex(p)

## The dark core of a cluster: a coarse ball with outward normals
static func _ball(st: SurfaceTool, c: Vector3, r: float, shade: float) -> void:
	var seg := 10
	var rings := 6
	var p := func(i: int, k: int) -> Vector3:
		var lat := PI * float(k) / rings - PI / 2.0
		var lon := TAU * float(i) / seg
		return Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
	var col := Color(shade, 0.0, 0.0)
	for k in rings:
		for i in seg:
			var a: Vector3 = p.call(i, k)
			var b: Vector3 = p.call(i + 1, k)
			var d: Vector3 = p.call(i + 1, k + 1)
			var e: Vector3 = p.call(i, k + 1)
			for tri in [[a, b, d], [a, d, e]]:
				for q in tri:
					st.set_normal(q)
					st.set_color(Color(shade * lerpf(0.7, 1.2, q.y * 0.5 + 0.5), 0.0, 0.0))
					st.add_vertex(c + q * r)

## The dark core of a pine tier: an open cone hanging from `apex`
static func _cone(st: SurfaceTool, apex: Vector3, r: float, h: float, shade: float) -> void:
	var seg := 12
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var b0 := apex + Vector3(cos(a0) * r, -h, sin(a0) * r)
		var b1 := apex + Vector3(cos(a1) * r, -h, sin(a1) * r)
		var n := (Vector3(cos((a0 + a1) / 2.0), 0, sin((a0 + a1) / 2.0)) + Vector3.UP * 0.8).normalized()
		_tri(st, apex, b1, b0, n, Color(shade, 0.0, 0.0))
