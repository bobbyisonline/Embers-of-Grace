class_name Grass3D
extends RefCounted

## Thick grass for a 3D close-up's field: some sixteen thousand clumps of curved
## blades, drawn as one multimesh, swaying in gusts of wind. Dense round the fight
## (it brushes the fighters' boots), thinning toward the hills, none on the road.
## Darker at the root and lighter at the tip, with dry patches here and there.
## Built in Stage3D's frame: the fight along X, the camera on the +Z side. Metres.

const BLADES := 7                 # blades in a clump
const SEGMENTS := 3               # each blade bends in this many pieces

static var _shader: Shader

static func plant(root: Node3D, look: String, night: bool, land: FastNoiseLite, rng: RandomNumberGenerator) -> void:
	var dry := FastNoiseLite.new()
	dry.seed = rng.randi()
	dry.frequency = 0.12
	var tall := FastNoiseLite.new()
	tall.seed = rng.randi()
	tall.frequency = 0.3
	var spots: Array = []      # [Transform3D, Color]
	# Bands from near to far: [z from, z to, x half-width, spacing]
	for band in [[3.5, -6.0, 17.0, 0.17], [-6.0, -14.0, 24.0, 0.26], [-14.0, -26.0, 34.0, 0.42], [-26.0, -42.0, 42.0, 0.7]]:
		var step: float = band[3]
		var z: float = band[0]
		while z > band[1]:
			var x: float = -band[2]
			while x < band[2]:
				var px := x + rng.randf_range(0.0, step)
				var pz := z - rng.randf_range(0.0, step)
				x += step
				var off_road := Stage3D._off_road(look, px, pz)
				var verge := look == "road" and absf(pz - Stage3D.road_z(px)) < 1.9
				if not off_road:
					continue
				var h := rng.randf_range(0.75, 1.25) * (1.0 + 0.35 * tall.get_noise_2d(px, pz))
				if verge:
					h *= 0.55          # trampled short along the road
				if look == "forest":
					h *= 1.2
				var far := clampf(-pz / 42.0, 0.0, 1.0)
				var w := 1.0 + far * 2.4   # far clumps spread wider to fill the ground
				var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h, w))
				var at := Vector3(px, Stage3D.height(px, pz, land) - 0.02, pz)
				var d := clampf(dry.get_noise_2d(px, pz) * 1.6, 0.0, 1.0)
				var tint := Color(1, 1, 1).lerp(Color(1.35, 1.15, 0.7), d * 0.8)
				tint = tint * rng.randf_range(0.85, 1.1)
				spots.append([Transform3D(basis, at), tint])
			z -= step
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _clump()
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i][0])
		mm.set_instance_color(i, spots[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _material(look, night)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)

## One clump: BLADES curved, tapering blades round a small circle, leaning outward.
## UV.y runs 0 at the root to 1 at the tip (the shader shades and sways by it).
static func _clump() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in BLADES:
		var yaw := TAU * b / BLADES + rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(yaw), 0, sin(yaw))
		var side := Vector3(-out.z, 0, out.x)
		var base := out * rng.randf_range(0.0, 0.09)
		var height := rng.randf_range(0.26, 0.46)
		var width := rng.randf_range(0.025, 0.04)
		var lean := rng.randf_range(0.08, 0.2)
		var pts: Array = []       # [left, right, v] per level, then the tip
		for k in SEGMENTS:
			var v := float(k) / SEGMENTS
			var c := base + out * lean * v * v + Vector3.UP * height * v
			var hw := width * (1.0 - v * 0.75) / 2.0
			pts.append([c - side * hw, c + side * hw, v])
		var tip := base + out * lean + Vector3.UP * height
		for k in SEGMENTS:
			var a: Array = pts[k]
			var up := Vector3.UP.lerp(out, 0.3).normalized()
			if k + 1 < SEGMENTS:
				var n: Array = pts[k + 1]
				_vert(st, a[0], a[2], up)
				_vert(st, n[0], n[2], up)
				_vert(st, a[1], a[2], up)
				_vert(st, a[1], a[2], up)
				_vert(st, n[0], n[2], up)
				_vert(st, n[1], n[2], up)
			else:
				_vert(st, a[0], a[2], up)
				_vert(st, tip, 1.0, up)
				_vert(st, a[1], a[2], up)
	return st.commit()

static func _vert(st: SurfaceTool, p: Vector3, v: float, n: Vector3) -> void:
	st.set_normal(n)
	st.set_uv(Vector2(0.5, v))
	st.set_color(Color.WHITE)
	st.add_vertex(p)

static func _material(look: String, night: bool) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform vec3 root_color : source_color = vec3(0.16, 0.25, 0.09);
uniform vec3 tip_color : source_color = vec3(0.56, 0.66, 0.29);
uniform float wind = 0.11;
uniform vec2 wind_dir = vec2(0.9, 0.35);

varying float tip;
varying vec3 tint;

void vertex() {
	tip = UV.y;
	tint = COLOR.rgb;
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	// Gusts roll across the field; each clump also flutters a little on its own
	float wave = dot(at.xz, wind_dir) * 0.45 - TIME * 1.7;
	float gust = sin(wave) * 0.55 + sin(wave * 0.37 + 1.3) * 0.45;
	float flutter = sin(TIME * 4.3 + at.x * 3.1 + at.z * 2.3) * 0.18;
	vec3 push = vec3(wind_dir.x, 0.0, wind_dir.y) * (gust + flutter + 0.35) * wind * tip * tip;
	push.y = -length(push) * 0.4;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * push;
}

void fragment() {
	ALBEDO = mix(root_color, tip_color, smoothstep(0.0, 1.0, tip)) * tint;
	AO = mix(0.45, 1.0, tip);
	AO_LIGHT_AFFECT = 0.6;
	BACKLIGHT = vec3(0.25, 0.3, 0.12) * tip;
	ROUGHNESS = 1.0;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _shader
	if look == "forest":
		m.set_shader_parameter("root_color", Color(0.12, 0.2, 0.08))
		m.set_shader_parameter("tip_color", Color(0.42, 0.55, 0.24))
	if night:
		m.set_shader_parameter("wind", 0.07)
	return m
