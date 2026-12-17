class_name Map3D
extends RefCounted

## A battle map in 3D, built from the same ASCII rows as the 2D map (see TileArt.LEGEND),
## in the same hand as the clash close-ups (Stage3D, Grass3D, Foliage3D, Scenery3D), so
## the fighters stand in the world they're drawn for:
##   the ground is one rolling sheet, flat over the grid and rising into hills beyond
##   it, painted by a shader from a mask of the map: grass in two greens with dry
##   patches, mud roads with damp edges and puddles, trodden earth along the paths
##   from each door to the road, round the well and by the graves;
##   grass grows on it (Grass3D's blades, cut down to the grid), with wildflowers;
##   houses are timber-framed cottages in plaster and thatch (or stone and slate),
##   with doors, shuttered windows, chimneys and smoke, lit from within at night; a
##   house marked with the plague cross is boarded up and dark. Each is lived in: a
##   woodpile on its gable, a water butt, a bench, sacks by the door, a ladder;
##   a village carries on past the map's edge, its cottages with gardens and a
##   haystack; open country has a field fence and a hedge, stumps and stones;
##   trees are Foliage3D's leafy crowns, the woods round the edge as multimeshes;
##   props (the cart, well, barrels, graves, crates) are low-poly models in the
##   close-ups' textured surfaces, inked like the figures.
## Anything without a model (rare) is WorldArt's sprite, stood upright.
##
## The sizes are the grid's, not life: a cell is a metre and the figures stand about
## 1.2 m (BattleView3D.UnitMirror.FIG_SCALE), so a cottage's walls are 1.3 m high.
## Map space: tile (x, y) covers x..x+1, z = y..y+1 on the ground (y = 0); north is -Z.

const LEAN := 18.0                 # degrees standing sprites lean back toward the camera
const WALL_H := 1.3                # metres of wall up to the eaves
const EAVE := 0.2                  # how far roofs hang past the walls
const INSET := 0.06                # walls stand this far in from their tiles' edges
const PX := 1.0 / WorldArt.TILE    # metres per map-art pixel
const MODELS := "TCbWgciBLovmuPH+s" # map tiles built as 3D models rather than sprites (Town3D the rest)
const BARE := "~sPLH"               # built on bare ground: no grass (water, the bridge, walls)
const TREE_SCALE := 0.5             # Stage3D's 4 m trees, brought down to the grid
const MARGIN := 16                  # tiles of ground mask beyond the map on every side
const GRASS_H := 0.42               # Grass3D's clumps, cut to the grid
const ROAD := "=_"

## Build it. `night` lights the windows. Returns {"root": Node3D, "occluders":
##   [{"node", "rect": Rect2i, "kind"}], "doors": [Vector3]}. An occluder is something
##   tall enough to hide what stands just north of it; `rect` is the tiles it can hide
##   (BattleView3D fades it). Doors are lit doorways (BattleView3D lamps them at night).
static func build(rows: Array, night := false) -> Dictionary:
	if "".join(rows).contains("w"):
		return Town3D.interior(rows, night)
	var root := Node3D.new()
	var models := WorldArt._Map.new(rows)
	# The ground is drawn as if water, the bridge and the walls were bare earth
	var land: Array = []
	for r in rows:
		var line: String = r
		for ch in BARE:
			line = line.replace(ch, "_")
		land.append(line)
	var map := WorldArt._Map.new(land)
	var occluders: Array = []
	var doors: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = map.w * 17 + map.h * 3
	var land_noise := FastNoiseLite.new()
	land_noise.seed = map.w * 131 + map.h
	land_noise.frequency = 0.09

	var g := Ground.new(map)
	root.add_child(_terrain(map, land_noise, g, night))
	var water: MeshInstance3D = Town3D.water(rows)
	if water:
		root.add_child(water)

	# Houses on the map
	var seen := {}
	for y in map.h:
		for x in map.w:
			var p := Vector2i(x, y)
			if seen.has(p) or not WorldArt.BUILDING.contains(map.at(x, y)):
				continue
			var house := _map_house(map, p, seen, night)
			root.add_child(house.node)
			occluders.append({"node": house.node, "rect": house.shadow_rect, "kind": "house"})
			doors.append_array(house.doors)

	# Beyond the edge: the village going on, or open country
	var blocked: Array = []     # Rect2s off the map that trees and grass keep out of
	if g.houses > 0:
		doors.append_array(_village(root, map, g, rng, night, blocked))
	else:
		_country(root, map, g, rng, blocked)

	# Trees and props as models; anything without one stays an upright sprite
	for y in map.h:
		for x in map.w:
			var ch: String = models.at(x, y)
			var model := _prop(ch, x, y, rng)
			if model == null and MODELS.contains(ch):
				model = Town3D.prop(ch, models, x, y, rng)
			if model == null:
				continue
			model.position += Vector3(x + 0.5, 0, y + 0.5)
			root.add_child(model)
			if ch == "T":
				occluders.append({"node": model, "rect": Rect2i(x - 1, y - 1, 3, 2), "kind": "model"})
			elif ch == "H":
				# The town wall hides whoever walks along behind it
				var run := 1
				while models.at(x + run, y) == "H":
					run += 1
				occluders.append({"node": model, "rect": Rect2i(x, y - 3, run, 3), "kind": "model"})
			elif ch in ["v", "m"]:
				occluders.append({"node": model, "rect": Rect2i(x, y - 1, 2, 1), "kind": "model"})
	_woods(root, map, land_noise, g, rng, blocked)
	_grass(root, map, land_noise, g, rng, night, blocked)
	_flowers(root, map, land_noise, g, rng, night, blocked)

	var objects: Array = []
	WorldArt._collect_objects(models, objects, [])
	for o in objects:
		var base: Vector2 = o.base
		var tile := Vector2i(int(base.x / WorldArt.TILE), int((base.y - 1.0) / WorldArt.TILE))
		var ch: String = models.at(tile.x, tile.y)
		if WorldArt.BUILDING.contains(ch) or MODELS.contains(ch) or Town3D.RUNS.contains(ch):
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

# --- The ground -------------------------------------------------------------------

## What the ground is where: a mask of the map and the land round it, one pixel a
## tile (r: road, g: dry grass, b: trodden earth, a: under a house), and a tile of
## noise. The ground shader paints from both; the same sums here say where grass
## can grow, so the blades stop where the shader's mud begins.
class Ground:
	var map
	var mask: Image
	var noise: PackedByteArray
	var noise_img: Image
	var houses := 0
	const N := 256

	func _init(m) -> void:
		map = m
		var n := FastNoiseLite.new()
		n.seed = 4127
		n.frequency = 0.018
		n.fractal_octaves = 4
		noise_img = n.get_seamless_image(N, N)
		noise_img.convert(Image.FORMAT_L8)
		noise = noise_img.get_data()
		_paint()

	func _paint() -> void:
		var M := Map3D.MARGIN
		mask = Image.create(map.w + 2 * M, map.h + 2 * M, false, Image.FORMAT_RGBA8)
		mask.fill(Color(0, 0, 0, 0))
		var walk: Dictionary = {}       # tiles a path can cross
		var road: Dictionary = {}
		for y in map.h:
			for x in map.w:
				var ch: String = map.at(x, y)
				var under: String = map.under_at(x, y)
				var is_road := Map3D.ROAD.contains(ch) or (not WorldArt.BUILDING.contains(ch) and Map3D.ROAD.contains(under))
				if ch == "W":
					is_road = _roads_round(x, y) >= 2
				if is_road:
					road[Vector2i(x, y)] = true
					_put_px(x, y, 0, 1.0)
					if ch == "_" or under == "_":
						_put_px(x, y, 2, 0.5)
				if ch == "," or under == ",":
					_put_px(x, y, 1, 1.0)
				if WorldArt.BUILDING.contains(ch):
					_put_px(x, y, 3, 1.0)
					houses += 1
				elif not TileArt.is_solid(ch):
					walk[Vector2i(x, y)] = true
		# Roads run on off the map's edges
		for p in road:
			var outs: Array = []
			if p.x == 0: outs.append(Vector2i(-1, 0))
			if p.x == map.w - 1: outs.append(Vector2i(1, 0))
			if p.y == 0: outs.append(Vector2i(0, -1))
			if p.y == map.h - 1: outs.append(Vector2i(0, 1))
			for d in outs:
				for k in range(1, M + 1):
					_put_px(p.x + d.x * k, p.y + d.y * k, 0, 1.0)
		# Trodden: the verges, round the well, the graves, and a path from each door to the road
		for y in map.h:
			for x in map.w:
				var ch: String = map.at(x, y)
				if ch in ["W", "g", "o"]:
					for dy in range(-1, 2):
						for dx in range(-1, 2):
							_raise(x + dx, y + dy, 2, 0.75 if ch == "W" else 0.45)
				if road.has(Vector2i(x, y)):
					for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						if not road.has(Vector2i(x, y) + d):
							_raise(x + d.x, y + d.y, 2, 0.3)
				if ch in ["D", "X", "V"] and not WorldArt.BUILDING.contains(map.at(x, y + 1)):
					var start := Vector2i(x, y + 1)
					_raise(start.x, start.y, 2, 1.0)
					if not road.is_empty():
						for step in _path(start, road, walk):
							_raise(step.x, step.y, 2, 0.85 if ch != "X" else 0.45)

	func _roads_round(x: int, y: int) -> int:
		var n := 0
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if Map3D.ROAD.contains(map.at(x + d.x, y + d.y)):
				n += 1
		return n

	## The shortest walk from `start` to any road tile
	func _path(start: Vector2i, road: Dictionary, walk: Dictionary) -> Array:
		var came := {start: start}
		var queue: Array = [start]
		while not queue.is_empty():
			var p: Vector2i = queue.pop_front()
			if road.has(p):
				var out: Array = []
				while p != start:
					out.append(p)
					p = came[p]
				return out
			for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
				var q: Vector2i = p + d
				if not came.has(q) and (walk.has(q) or road.has(q)):
					came[q] = p
					queue.append(q)
		return []

	func _put_px(x: int, y: int, ch: int, v: float) -> void:
		var px := x + Map3D.MARGIN
		var py := y + Map3D.MARGIN
		if px < 0 or py < 0 or px >= mask.get_width() or py >= mask.get_height():
			return
		var c := mask.get_pixel(px, py)
		c[ch] = v
		mask.set_pixel(px, py, c)

	func _raise(x: int, y: int, ch: int, v: float) -> void:
		var px := x + Map3D.MARGIN
		var py := y + Map3D.MARGIN
		if px < 0 or py < 0 or px >= mask.get_width() or py >= mask.get_height():
			return
		var c := mask.get_pixel(px, py)
		c[ch] = maxf(c[ch], v)
		mask.set_pixel(px, py, c)

	## The noise tile at uv (repeating), 0..1, as the shader's linear sampler reads it
	func n(u: float, v: float) -> float:
		var x := fposmod(u * N - 0.5, N)
		var y := fposmod(v * N - 0.5, N)
		var x0 := int(x)
		var y0 := int(y)
		var fx := x - x0
		var fy := y - y0
		var x1 := (x0 + 1) % N
		var y1 := (y0 + 1) % N
		var a := lerpf(noise[y0 * N + x0], noise[y0 * N + x1], fx)
		var b := lerpf(noise[y1 * N + x0], noise[y1 * N + x1], fx)
		return lerpf(a, b, fy) / 255.0

	func _mask(x: float, z: float) -> Color:
		var u := x + Map3D.MARGIN - 0.5
		var v := z + Map3D.MARGIN - 0.5
		var w := mask.get_width()
		var h := mask.get_height()
		var x0 := clampi(floori(u), 0, w - 1)
		var y0 := clampi(floori(v), 0, h - 1)
		var x1 := clampi(x0 + 1, 0, w - 1)
		var y1 := clampi(y0 + 1, 0, h - 1)
		var fx := clampf(u - floorf(u), 0.0, 1.0)
		var fy := clampf(v - floorf(v), 0.0, 1.0)
		var a := mask.get_pixel(x0, y0).lerp(mask.get_pixel(x1, y0), fx)
		var b := mask.get_pixel(x0, y1).lerp(mask.get_pixel(x1, y1), fx)
		return a.lerp(b, fy)

	## How much road, trodden earth and house there is at (x, z), as the shader has it
	func at(x: float, z: float) -> Vector3:
		var warp := Vector2(n(x * 0.13 + 0.5, z * 0.13), n(x * 0.13, z * 0.13 + 0.5)) - Vector2(0.5, 0.5)
		var mid := n(x * 0.21 + 0.37, z * 0.21 + 0.11)
		var m := _mask(x + warp.x * 0.55, z + warp.y * 0.55)
		var road := smoothstep(0.42, 0.58, m.r + (mid - 0.5) * 0.3)
		var worn := smoothstep(0.25, 0.75, m.b + (mid - 0.5) * 0.6)
		return Vector3(road, worn, m.a)

	func mask_texture() -> ImageTexture:
		return ImageTexture.create_from_image(mask)

	func noise_texture() -> ImageTexture:
		var img := noise_img.duplicate() as Image
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)

static var _ground_shader: Shader

## The ground: flat over the map, rising into hills beyond it, all one smooth sheet
static func _terrain(map, land: FastNoiseLite, g: Ground, night: bool) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var step := 0.5
	var x0 := -40.0
	var z0 := -40.0
	var nx := int((map.w + 80) / step)
	var nz := int((map.h + 70) / step)
	var hs: Array = []
	for k in nz + 1:
		var line := PackedFloat32Array()
		line.resize(nx + 1)
		for i in nx + 1:
			line[i] = hill_height(map, land, x0 + i * step, z0 + k * step)
		hs.append(line)
	for k in nz:
		for i in nx:
			var xa := x0 + i * step
			var za := z0 + k * step
			var v := [Vector3(xa, hs[k][i], za), Vector3(xa + step, hs[k][i + 1], za),
				Vector3(xa + step, hs[k + 1][i + 1], za + step), Vector3(xa, hs[k + 1][i], za + step)]
			for j in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(v[j])
	st.index()
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	if _ground_shader == null:
		_ground_shader = Shader.new()
		_ground_shader.code = """
shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 mask_origin;
uniform vec2 mask_size;
uniform vec3 grass_a : source_color = vec3(0.30, 0.42, 0.19);
uniform vec3 grass_b : source_color = vec3(0.38, 0.49, 0.23);
uniform vec3 dry : source_color = vec3(0.53, 0.52, 0.31);
uniform vec3 path : source_color = vec3(0.45, 0.39, 0.28);
uniform vec3 mud_a : source_color = vec3(0.27, 0.21, 0.15);
uniform vec3 mud_b : source_color = vec3(0.42, 0.33, 0.23);
uniform float wet = 0.0;

varying vec3 world;
varying vec3 world_normal;

float g(vec2 uv) {
	return texture(grain, uv).r;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// A little height for the surface's relief: clods and ruts in the mud, tufts in the turf
float relief(vec2 p) {
	return g(p * 1.3 + vec2(0.71, 0.53)) * 0.55 + g(p * 5.1 + vec2(0.19, 0.83)) * 0.45;
}

void fragment() {
	vec2 p = world.xz;
	float big = g(p * 0.045);
	float mid = g(p * 0.21 + vec2(0.37, 0.11));
	float fine = g(p * 1.3 + vec2(0.71, 0.53));
	float grit = g(p * 5.1 + vec2(0.19, 0.83));
	vec2 warp = vec2(g(p * 0.13 + vec2(0.5, 0.0)), g(p * 0.13 + vec2(0.0, 0.5))) - 0.5;
	vec4 m = texture(mask, (p + warp * 0.55 - mask_origin) / mask_size);
	float r = m.r + (mid - 0.5) * 0.3;
	float road = smoothstep(0.42, 0.58, r);
	float worn = max(smoothstep(0.25, 0.75, m.b + (mid - 0.5) * 0.6), m.a);
	float dryness = smoothstep(0.3, 0.7, m.g + (big - 0.5) * 0.8);

	vec3 grass = mix(grass_a, grass_b, smoothstep(0.3, 0.7, big));
	grass *= 0.86 + 0.22 * fine + 0.08 * grit;
	grass = mix(grass, dry * (0.9 + 0.2 * fine), dryness * 0.85);
	grass = mix(grass, dry, clamp(world.y / 8.0, 0.0, 0.25));   // paler up the hills
	vec3 col = mix(grass, path * (0.82 + 0.3 * fine + 0.1 * grit), worn * 0.8);

	vec3 mud = mix(mud_a, mud_b, smoothstep(0.25, 0.75, mid)) * (0.8 + 0.32 * fine + 0.12 * grit);
	// Darker and damp where the grass gives out along the road's edges
	mud *= 1.0 - 0.22 * (1.0 - smoothstep(0.5, 0.75, r));
	col = mix(col, mud, road);
	// Puddles lying in the low spots of the mud
	float low = g(p * 0.5 + vec2(0.13, 0.77)) * 0.7 + mid * 0.3;
	float pud = road * smoothstep(0.715 - wet * 0.02, 0.735 - wet * 0.02, low) * smoothstep(0.7, 0.85, r);
	// still water: dark, catching a little of the sky
	col = mix(col, mix(mud_a * 0.4, vec3(0.2, 0.23, 0.26), 0.3), pud * 0.9);
	ALBEDO = col;
	// Relief: strong in the mud, gentle in the turf, none on still water
	float e = 0.02;
	float h0 = relief(p);
	vec2 slope = vec2(relief(p + vec2(e, 0.0)) - h0, relief(p + vec2(0.0, e)) - h0) / e;
	float depth = mix(mix(0.012, 0.02, worn), 0.05, road) * (1.0 - pud);
	vec3 n = normalize(world_normal - vec3(slope.x, 0.0, slope.y) * depth);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(1.0, 0.2, pud);
	SPECULAR = mix(0.15, 0.35, pud);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = _ground_shader
	mat.set_shader_parameter("mask", g.mask_texture())
	mat.set_shader_parameter("grain", g.noise_texture())
	mat.set_shader_parameter("mask_origin", Vector2(-MARGIN, -MARGIN))
	mat.set_shader_parameter("mask_size", Vector2(g.mask.get_width(), g.mask.get_height()))
	mat.set_shader_parameter("wet", 1.0 if night else 0.0)
	mi.material_override = mat
	return mi

## Ground height beyond the map: flat over it, rising into hills further out
static func hill_height(map, land: FastNoiseLite, x: float, z: float) -> float:
	var dx := maxf(maxf(-x, x - map.w), 0.0)
	var dz := maxf(maxf(-z, z - map.h), 0.0)
	var d := Vector2(dx, dz).length()
	var rise := smoothstep(0.8, 9.0, d)
	if z > map.h:
		rise *= 0.4   # lower in front, between the camera and the field
	return rise * (1.6 + 2.4 * (land.get_noise_2d(x, z) * 0.5 + 0.5)) + d * 0.08 * rise

# --- Grass, flowers, woods ---------------------------------------------------------

static func _blocked(blocked: Array, x: float, z: float) -> bool:
	for r in blocked:
		if (r as Rect2).has_point(Vector2(x, z)):
			return true
	return false

## Grass3D's blades over the map and the land round it: none on the mud or under
## the houses, short where it's trodden, and thinning out over the hills
static func _grass(root: Node3D, map, land: FastNoiseLite, g: Ground, rng: RandomNumberGenerator, night: bool, blocked: Array) -> void:
	var tall := FastNoiseLite.new()
	tall.seed = rng.randi()
	tall.frequency = 0.3
	var spots: Array = []
	var z := -7.0
	while z < map.h + 4.0:
		var x := -8.0
		while x < map.w + 8.0:
			var on_map: bool = x > -0.5 and z > -0.5 and x < map.w + 0.5 and z < map.h + 0.5
			var step := 0.15 if on_map else 0.24
			var px := x + rng.randf_range(0.0, step)
			var pz := z + rng.randf_range(0.0, step)
			x += step
			var at := g.at(px, pz)
			if at.x > 0.3 or at.z > 0.3 or _blocked(blocked, px, pz):
				continue
			var h := GRASS_H * rng.randf_range(0.75, 1.2) * (1.0 + 0.35 * tall.get_noise_2d(px, pz))
			h *= 1.0 - 0.6 * at.y - 0.5 * at.x
			if h < 0.12:
				continue
			var w := 0.7 * (1.0 if on_map else 1.4)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h, w))
			var tint := Color(1, 1, 1).lerp(Color(1.3, 1.15, 0.75), at.y * 0.6) * rng.randf_range(0.85, 1.08)
			spots.append([Transform3D(basis, Vector3(px, hill_height(map, land, px, pz) - 0.01, pz)), tint])
		z += 0.15 if (z > -0.5 and z < map.h + 0.5) else 0.24
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Grass3D._clump()
	mm.instance_count = spots.size()
	for i in spots.size():
		mm.set_instance_transform(i, spots[i][0])
		mm.set_instance_color(i, spots[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var mat := Grass3D._material("grass", night).duplicate() as ShaderMaterial
	mat.set_shader_parameter("wind", 0.05 if not night else 0.035)
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)

## Wildflowers in patches through the grass, small and muted
static func _flowers(root: Node3D, map, land: FastNoiseLite, g: Ground, rng: RandomNumberGenerator, night: bool, blocked: Array) -> void:
	var head := Scenery3D._merge([
		[Scenery3D._blob(0.035, 0.6, 6), Transform3D(Basis.IDENTITY, Vector3.ZERO)],
		[Scenery3D._blob(0.018, 1.0, 6), Transform3D(Basis.IDENTITY, Vector3(0, 0.012, 0))],
	])
	var stem := Scenery3D._box(Vector3(0.008, 1.0, 0.008))
	var heads: Array = []
	var head_c: Array = []
	var stems: Array = []
	var stem_c: Array = []
	var palette := [Color("#e8e2d0"), Color("#d8b848"), Color("#9a80c0"), Color("#e8e2d0"), Color("#c87060")]
	var patch := FastNoiseLite.new()
	patch.seed = rng.randi()
	patch.frequency = 0.35
	for i in 1800:
		var x := rng.randf_range(-6.0, map.w + 6.0)
		var z := rng.randf_range(-5.0, map.h + 2.0)
		if patch.get_noise_2d(x, z) < 0.25:
			continue
		var at := g.at(x, z)
		if at.x > 0.1 or at.y > 0.4 or at.z > 0.1 or _blocked(blocked, x, z):
			continue
		var h := rng.randf_range(0.14, 0.26)
		var p := Vector3(x, hill_height(map, land, x, z), z)
		stems.append(Transform3D(Basis.IDENTITY.scaled(Vector3(1, h, 1)), p + Vector3(0, h / 2.0, 0)))
		stem_c.append(Color("#4a6a2c"))
		heads.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * 0.6), p + Vector3(0, h, 0)))
		var c: Color = palette[rng.randi() % palette.size()]
		head_c.append(c.darkened(0.45) if night else c)
	Scenery3D._many(root, stem, stems, stem_c, false)
	Scenery3D._many(root, head, heads, head_c, false)

## Woods round the map, thickening up the hills: near trees with Foliage3D's full
## crowns (casting shadow onto the field), further ones with its lighter far crowns
static func _woods(root: Node3D, map, land: FastNoiseLite, g: Ground, rng: RandomNumberGenerator, blocked: Array) -> void:
	var village := g.houses > 0
	var spots: Array = []
	var start := 4.6 if village else 2.2
	var rows := [-2.2, -3.6, -5.2, -7.0, -9.0, -11.0]
	for x in range(-14, map.w + 14):
		for row in rows:
			if -row < start:
				continue
			if rng.randf() < 0.7:
				spots.append(Vector2(x + rng.randf_range(0.0, 0.9), row + rng.randf_range(-0.5, 0.8)))
	for y in range(-4, map.h + 3):
		for col in [-1.8, -3.2, -5.0, -7.0, map.w + 1.8, map.w + 3.2, map.w + 5.0, map.w + 7.0]:
			var out := maxf(-col, col - map.w)
			if village and out < 4.0:
				continue
			if rng.randf() < 0.6:
				spots.append(Vector2(col + rng.randf_range(-0.4, 0.4), y + rng.randf_range(0.0, 0.9)))
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.09
	trunk.bottom_radius = 0.2
	trunk.height = 2.6
	trunk.radial_segments = 7
	trunk.rings = 1
	var trunk_mesh := Scenery3D._merge([[trunk, Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 0))]])
	var near_shapes := [
		[[Vector3(0, 2.7, 0), 1.05], [Vector3(0.6, 2.35, 0.25), 0.8], [Vector3(-0.5, 3.2, -0.2), 0.75]],
		[[Vector3(0, 2.6, 0), 0.95], [Vector3(-0.65, 2.4, 0.3), 0.75], [Vector3(0.35, 3.3, 0.1), 0.7], [Vector3(0.5, 2.5, -0.5), 0.6]],
		[[Vector3(0, 2.9, 0), 1.15], [Vector3(0.2, 2.3, 0.6), 0.7]],
	]
	var kinds := {}    # mesh key -> [mesh, material, transforms, tints, shadows]
	var trunks: Array = []
	for p in spots:
		var px: float = p.x
		var pz: float = p.y
		if g.at(px, pz).x > 0.05 or g.at(px, pz).z > 0.05 or _blocked(blocked, px, pz):
			continue
		var out := maxf(maxf(-px, px - map.w), -pz)
		var near := out < 5.5
		var s := TREE_SCALE * rng.randf_range(0.85, 1.3)
		var tf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s),
			Vector3(px, hill_height(map, land, px, pz) - 0.03, pz))
		trunks.append(tf)
		var pine := rng.randf() < 0.3
		var key := ""
		if near:
			var v := rng.randi() % 3
			key = "pine_near" if pine else "broad_near_%d" % v
			if not kinds.has(key):
				var mesh: Mesh = Foliage3D.pine("pine_near", 0.22, 70.0, 11) if pine else Foliage3D.crown(key, near_shapes[v], 0.15, 75.0, 20 + v)
				var base: Color = Foliage3D.PINE if pine else Foliage3D.BROAD.lerp([Color("#56783a"), Color("#3f6229"), Color("#4d7231")][v], 0.6)
				kinds[key] = [mesh, Foliage3D.material(base, 0.03), [], [], true]
		else:
			key = "pine_far" if pine else "broad_far"
			if not kinds.has(key):
				var mesh: Mesh = Foliage3D.pine("pine_far", 0.42, 16.0, 31) if pine else Foliage3D.crown("broad_far",
					[[Vector3(0, 2.4, 0), 1.0], [Vector3(0.55, 2.1, 0.2), 0.8], [Vector3(-0.4, 2.85, -0.2), 0.75]], 0.36, 14.0, 32)
				kinds[key] = [mesh, Foliage3D.material(Foliage3D.PINE if pine else Foliage3D.BROAD, 0.02), [], [], false]
		kinds[key][2].append(tf)
		kinds[key][3].append(Color(1, 1, 1).darkened(rng.randf_range(0.0, 0.2)).lerp(Color(1.12, 1.06, 0.85), rng.randf() * 0.4))
	for key in kinds:
		var k: Array = kinds[key]
		Scenery3D._leafy(root, k[0], k[2], k[3], k[1], k[4])
	_multi(root, trunk_mesh, trunks, Foliage3D.bark())

## Copies of one mesh in one material
static func _multi(root: Node3D, mesh: Mesh, transforms: Array, mat: Material, shadows := true) -> void:
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	if not shadows:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mmi)

# --- Houses -------------------------------------------------------------------------

## A house from its tiles: the flood fill WorldArt._building uses, then a cottage on
## them, the ridge running east-west and the doors on the south side
static func _map_house(map, start: Vector2i, seen: Dictionary, night: bool) -> Dictionary:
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
	# Which sides have open ground next to them, for the woodpile, the bench...
	var free := {}
	for side in ["w", "e", "s"]:
		var ok := true
		for i in (depth if side != "s" else cols):
			var t := Vector2i(x0 - 1, y0 + i) if side == "w" else (Vector2i(x1 + 1, y0 + i) if side == "e" else Vector2i(x0 + i, y1 + 1))
			var ch: String = map.at(t.x, t.y)
			if ch != "" and TileArt.is_solid(ch):
				ok = false
		free[side] = ok
	var built := _cottage(cols, depth, {"stone": stone, "seed": CharacterArt._h(start.x, start.y),
		"doors": door_list, "night": night, "free": free})
	var node: Node3D = built.node
	node.position = Vector3(x0, 0, y0)
	var doors: Array = []
	for d in built.doors:
		doors.append(node.position + (d as Vector3))
	# What it can hide: the rows just north of it, as far as its roof reaches up
	# (at the camera's 40 degrees, a height h hides 1.19 h of ground behind it: the
	# back wall from the north edge, the ridge from the middle)
	var reach := int(ceil(maxf(WALL_H * 1.19, built.top * 1.19 - depth / 2.0) - 0.1))
	# Only those rows: the house's own tiles and the columns beside it hold nothing it
	# could hide, and fading for the cursor there made houses blink as it swept past
	return {"node": node, "shadow_rect": Rect2i(x0, y0 - reach, cols, reach), "doors": doors}

## A cottage on `cols` x `depth` tiles, its north-west corner at the origin, its front
## (south) at z = depth. opts: stone, seed, doors ([column, map char]), night, and free
## ({"w", "e", "s": bool}, which sides have room for things against the wall).
## Returns {"node", "doors": [lit doorways, local], "top": roof height}.
static func _cottage(cols: int, depth: int, opts: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(opts.get("seed", 1))
	var stone: bool = opts.get("stone", false)
	var night: bool = opts.get("night", false)
	var door_list: Array = opts.get("doors", [])
	var free: Dictionary = opts.get("free", {"w": true, "e": true, "s": true})
	var plague := false
	for d in door_list:
		if d[1] == "X":
			plague = true
	var lit := night and not plague and rng.randf() < 0.85
	var n := Node3D.new()
	var W := float(cols)
	var D := float(depth)
	var I := INSET
	var h := WALL_H + (0.15 if stone else 0.0)
	var rise := 0.45 * D + 0.12
	var top := h + rise
	var front := D - I

	var wall := Scenery3D._surface("stone", Color("#8e8880")) if stone else \
		Scenery3D._surface("plaster", [Color("#cbb995"), Color("#c2ad86"), Color("#d2c3a0"), Color("#bfae8e")][rng.randi() % 4])
	var timber := Scenery3D._surface("wood", Color("#4a3426"))
	var roof_mat := Scenery3D._surface("planks", Color("#5a6270")) if stone else \
		Scenery3D._surface("thatch", [Color("#8a6a3a"), Color("#7d6236"), Color("#94743e")][rng.randi() % 3])
	var footing := Scenery3D._surface("stone", Color("#8a8478"))

	# Walls on a stone footing
	_part(n, Scenery3D._box(Vector3(W - 2 * I, h, D - 2 * I)), wall, Vector3(W / 2.0, h / 2.0, D / 2.0))
	_part(n, Scenery3D._box(Vector3(W - 2 * I + 0.07, 0.14, D - 2 * I + 0.07)), footing, Vector3(W / 2.0, 0.06, D / 2.0))
	var gaps: Array = []       # x spans on the front wall kept clear of studs (doors, windows)
	if not stone:
		# The frame: corner posts, a rail at mid height and a plate under the eaves
		for x in [I, W - I]:
			for z in [I, front]:
				_part(n, Scenery3D._box(Vector3(0.09, h - 0.08, 0.09)), timber, Vector3(x, (h - 0.08) / 2.0, z))
		for y in [h * 0.5, h - 0.04]:
			_part(n, Scenery3D._box(Vector3(W - 2 * I + 0.035, 0.065, D - 2 * I + 0.035)), timber, Vector3(W / 2.0, y, D / 2.0))

	# Doors
	var doors: Array = []
	for d in door_list:
		var dx: float = float(d[0]) + 0.5
		var ch: String = d[1]
		var dw := 0.6 if ch == "V" else 0.46
		var dh := 1.05 if ch == "V" else 0.92
		gaps.append(Vector2(dx - dw / 2.0 - 0.06, dx + dw / 2.0 + 0.06))
		_part(n, Scenery3D._box(Vector3(dw, dh, 0.05)), Scenery3D._surface("planks", Color("#4a3624")), Vector3(dx, dh / 2.0 + 0.04, front + 0.015))
		_part(n, Scenery3D._box(Vector3(dw + 0.14, 0.07, 0.07)), footing if stone else timber, Vector3(dx, dh + 0.07, front + 0.02))
		for s in [-1.0, 1.0]:
			_part(n, Scenery3D._box(Vector3(0.06, dh, 0.06)), footing if stone else timber, Vector3(dx + s * (dw / 2.0 + 0.03), dh / 2.0 + 0.04, front + 0.02))
		_part(n, Scenery3D._box(Vector3(dw + 0.1, 0.04, 0.2)), footing, Vector3(dx, 0.02, front + 0.1))   # step
		if ch == "X":
			# The plague cross daubed on the door, and boards nailed across it
			var red := Stage3D._toon(Color("#8e2a20"))
			_part(n, Scenery3D._box(Vector3(0.07, 0.5, 0.012)), red, Vector3(dx, 0.58, front + 0.045))
			_part(n, Scenery3D._box(Vector3(0.32, 0.07, 0.012)), red, Vector3(dx, 0.66, front + 0.045))
			var board := Scenery3D._surface("planks", Color("#6e5a44"))
			_part(n, Scenery3D._box(Vector3(dw + 0.16, 0.06, 0.025)), board, Vector3(dx, 0.36, front + 0.06), Vector3(0, 0, 0.22))
			_part(n, Scenery3D._box(Vector3(dw + 0.16, 0.06, 0.025)), board, Vector3(dx, 0.8, front + 0.06), Vector3(0, 0, -0.18))
		elif lit:
			doors.append(Vector3(dx, 0.6, D + 0.25))

	# Windows on the front, away from the doors; one at the back
	var door_cols := {}
	for d in door_list:
		door_cols[int(d[0])] = true
	var wins: Array = []
	for c in cols:
		if door_cols.has(c) or (cols < 3 and (door_cols.has(c - 1) or door_cols.has(c + 1))):
			continue
		if not wins.is_empty() and wins[-1] == c - 1:
			continue
		wins.append(c)
	var glass: Material
	if lit:
		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.albedo_color = Color("#ffc060")
		gm.emission_enabled = true
		gm.emission = Color("#ffa040")
		gm.emission_energy_multiplier = 2.2
		glass = gm
	else:
		glass = Stage3D._toon(Color("#1e1a18"))
	var shutter := Scenery3D._surface("planks", [Color("#5a4a36"), Color("#4e5a48"), Color("#5e4632")][rng.randi() % 3])
	for c in wins:
		var wx: float = c + 0.5
		gaps.append(Vector2(wx - 0.24, wx + 0.24))
		_window(n, Vector3(wx, h * 0.6, front), 1.0, glass, timber, shutter, plague)
		if not plague and not night and rng.randf() < 0.4:
			_flower_box(n, Vector3(wx, h * 0.6 - 0.2, front + 0.06), rng)
	_window(n, Vector3(W / 2.0 + 0.3, h * 0.6, I), -1.0, glass, timber, shutter, plague)

	if not stone:
		# Studs between the openings, and a brace at each end of the front
		var x := I + 0.38
		while x < W - I - 0.2:
			var clear := true
			for gp in gaps:
				if x > (gp as Vector2).x and x < (gp as Vector2).y:
					clear = false
			if clear:
				_part(n, Scenery3D._box(Vector3(0.055, h - 0.1, 0.03)), timber, Vector3(x, (h - 0.1) / 2.0, front + 0.012))
				_part(n, Scenery3D._box(Vector3(0.055, h - 0.1, 0.03)), timber, Vector3(x, (h - 0.1) / 2.0, I - 0.012))
			x += 0.38
		for s in [-1.0, 1.0]:
			var bx := (I + 0.2) if s < 0 else (W - I - 0.2)
			var span := Vector2(0.32, h * 0.5)
			_part(n, Scenery3D._box(Vector3(0.05, span.length(), 0.03)), timber,
				Vector3(bx, h * 0.25, front + 0.014), Vector3(0, 0, s * atan2(span.x, span.y)))
		for gx in [I - 0.012, W - I + 0.012]:
			_part(n, Scenery3D._box(Vector3(0.03, h, 0.055)), timber, Vector3(gx, h / 2.0, D / 2.0))

	# The roof: two slopes overhanging all round, a rolled ridge, and thickness at the eaves
	var run := D / 2.0 - I
	var drop := EAVE * rise / run
	var xa := I - EAVE
	var xb := W - I + EAVE
	var zf := front + EAVE
	var zb := I - EAVE
	var ridge_a := Vector3(xa, top, D / 2.0)
	var ridge_b := Vector3(xb, top, D / 2.0)
	var front_a := Vector3(xa, h - drop, zf)
	var front_b := Vector3(xb, h - drop, zf)
	var back_a := Vector3(xa, h - drop, zb)
	var back_b := Vector3(xb, h - drop, zb)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri in [[ridge_a, front_b, front_a], [ridge_a, ridge_b, front_b], [ridge_b, back_a, back_b], [ridge_b, ridge_a, back_a]]:
		for v in tri:
			st.add_vertex(v)
	st.generate_normals()
	var roof_mesh := st.commit()
	var roof := MeshInstance3D.new()
	roof.mesh = roof_mesh
	roof.material_override = roof_mat
	n.add_child(roof)
	var under_mat := roof_mat.duplicate() as StandardMaterial3D
	under_mat.cull_mode = BaseMaterial3D.CULL_FRONT
	under_mat.albedo_color = roof_mat.albedo_color * Color(0.55, 0.55, 0.55)
	var under := MeshInstance3D.new()
	under.mesh = roof_mesh
	under.material_override = under_mat
	n.add_child(under)
	var slope := atan2(rise + drop, run + EAVE)
	var thick := 0.09 if not stone else 0.05
	var length := Vector2(run + EAVE, rise + drop).length()
	for s in [-1.0, 1.0]:
		# A slab under each slope gives the thatch its depth at the eaves and gables
		var mid := Vector3(W / 2.0, (top + h - drop) / 2.0 - thick * 0.6, D / 2.0 + s * (run + EAVE) / 2.0)
		_part(n, Scenery3D._box(Vector3(xb - xa, thick, length)), roof_mat, mid, Vector3(s * slope, 0, 0))
	# Courses: the thatch laid in bands down each slope, the lower edge of each a shade darker
	var course := roof_mat.duplicate() as StandardMaterial3D
	course.albedo_color = roof_mat.albedo_color * Color(0.8, 0.78, 0.74)
	for s in [-1.0, 1.0]:
		for f in ([0.3, 0.55, 0.8] if not stone else [0.25, 0.5, 0.75]):
			var along := Vector3(W / 2.0, top - (rise + drop) * f + 0.012, D / 2.0 + s * (run + EAVE) * f)
			_part(n, Scenery3D._box(Vector3(xb - xa - 0.01, 0.03, 0.06)), course, along, Vector3(s * slope, 0, 0))
	_part(n, Scenery3D._box(Vector3(xb - xa + 0.04, 0.13, 0.13)), roof_mat if not stone else footing,
		Vector3(W / 2.0, top - 0.02, D / 2.0), Vector3(PI / 4.0, 0, 0))
	# Gables
	var gable := SurfaceTool.new()
	gable.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		var gx := I if s < 0 else W - I
		var tri := [Vector3(gx, h, front), Vector3(gx, top - 0.05, D / 2.0), Vector3(gx, h, I)]
		if s > 0:
			tri.reverse()
		for v in tri:
			gable.add_vertex(v)
	gable.generate_normals()
	var gm2 := MeshInstance3D.new()
	gm2.mesh = gable.commit()
	gm2.material_override = wall
	n.add_child(gm2)
	if not stone:
		for gx in [I - 0.015, W - I + 0.015]:
			_part(n, Scenery3D._box(Vector3(0.03, rise - 0.1, 0.05)), timber, Vector3(gx, h + (rise - 0.1) / 2.0, D / 2.0))

	# A chimney, smoking when there's someone home
	if not stone and rng.randf() < 0.75:
		var cx := W - I - 0.45 if rng.randf() < 0.5 else I + 0.45
		var cz := D / 2.0 - 0.12
		_part(n, Scenery3D._box(Vector3(0.24, 0.8, 0.24)), Scenery3D._surface("stone", Color("#6e5a4a")), Vector3(cx, top - 0.05, cz))
		if not plague and (lit or rng.randf() < 0.6):
			n.add_child(_smoke(Vector3(cx, top + 0.4, cz), night))

	if not stone:
		_lived_in(n, W, D, free, rng, plague, night, lit)
	return {"node": n, "doors": doors, "top": top}

## A window in the wall facing `facing` (+1 south, -1 north) at `at`: a timber frame,
## glass (lit or dark), a sill, and shutters, closed if the house is shut up
static func _window(n: Node3D, at: Vector3, facing: float, glass: Material, timber: Material, shutter: Material, shut: bool) -> void:
	var z := at.z + facing * 0.012
	_part(n, Scenery3D._box(Vector3(0.36, 0.32, 0.04)), timber, Vector3(at.x, at.y, z))
	_part(n, Scenery3D._box(Vector3(0.27, 0.23, 0.05)), glass, Vector3(at.x, at.y, z))
	_part(n, Scenery3D._box(Vector3(0.025, 0.23, 0.06)), timber, Vector3(at.x, at.y, z))           # mullion
	_part(n, Scenery3D._box(Vector3(0.42, 0.04, 0.09)), timber, Vector3(at.x, at.y - 0.17, z + facing * 0.02))
	if shut:
		_part(n, Scenery3D._box(Vector3(0.32, 0.28, 0.03)), shutter, Vector3(at.x, at.y, z + facing * 0.03))
	else:
		for s in [-1.0, 1.0]:
			_part(n, Scenery3D._box(Vector3(0.15, 0.29, 0.025)), shutter, Vector3(at.x + s * 0.27, at.y, z + facing * 0.01))

static func _flower_box(n: Node3D, at: Vector3, rng: RandomNumberGenerator) -> void:
	_part(n, Scenery3D._box(Vector3(0.34, 0.07, 0.08)), Scenery3D._surface("planks", Color("#5a4430")), at)
	var leaf := Stage3D._toon(Color("#46602e"))
	var bloom := Stage3D._toon([Color("#c86858"), Color("#d8b848"), Color("#e0dccc")][rng.randi() % 3])
	for k in 5:
		var p := at + Vector3(-0.13 + k * 0.065, 0.05, rng.randf_range(-0.015, 0.015))
		_part(n, Scenery3D._blob(0.035, 0.8, 6), leaf if k % 2 == 0 else bloom, p)

## What makes a cottage look lived in, against its walls: a woodpile on a gable, a
## water butt at a front corner, a bench, sacks by the door, a ladder up to the eaves.
## Each stands within a hand's breadth of the wall, clear of the middle of the next tile.
static func _lived_in(n: Node3D, W: float, D: float, free: Dictionary, rng: RandomNumberGenerator, plague: bool, night: bool, lit: bool) -> void:
	var I := INSET
	var front := D - I
	var sides: Array = []
	if free.get("w", false):
		sides.append(-1.0)
	if free.get("e", false):
		sides.append(1.0)
	if not sides.is_empty():
		var s: float = sides[rng.randi() % sides.size()]
		_woodpile(n, Vector3((I - 0.13) if s < 0 else (W - I + 0.13), 0, D / 2.0 + 0.1), minf(D - 0.5, 1.2))
		sides.erase(s)
	if free.get("s", false):
		var corner := 1.0 if rng.randf() < 0.5 else -1.0
		if rng.randf() < 0.7:
			var butt := _barrel(_ink(0.012 / 0.6))
			butt.scale = Vector3.ONE * 0.6
			butt.position = Vector3((W - I - 0.16) if corner > 0 else (I + 0.16), 0, front + 0.15)
			n.add_child(butt)
		if not plague and rng.randf() < 0.55:
			# A bench along the front, on the other side from the butt
			var bx := (I + 0.45) if corner > 0 else (W - I - 0.45)
			var wood := Scenery3D._surface("planks", Color("#6a5038"))
			_part(n, Scenery3D._box(Vector3(0.6, 0.04, 0.15)), wood, Vector3(bx, 0.23, front + 0.11))
			for lx in [-0.24, 0.24]:
				_part(n, Scenery3D._box(Vector3(0.05, 0.22, 0.12)), wood, Vector3(bx + lx, 0.11, front + 0.11))
		elif rng.randf() < 0.6:
			var sack := Scenery3D._surface("cloth", Color("#a89070"))
			var sx := (I + 0.25) if corner > 0 else (W - I - 0.25)
			_part(n, Scenery3D._blob(0.11, 1.2, 14), sack, Vector3(sx, 0.11, front + 0.13))
			_part(n, Scenery3D._blob(0.09, 1.2, 14), sack, Vector3(sx + 0.17, 0.09, front + 0.12), Vector3(0, 0, 0.3))
	if not sides.is_empty() and rng.randf() < 0.45:
		# A ladder up the other gable to the eaves
		var s2: float = sides[0]
		var wood := Scenery3D._surface("wood", Color("#7a6040"))
		# Its foot out from the wall, its top against the eaves
		var lx := (I - 0.17) if s2 < 0 else (W - I + 0.17)
		var lean := s2 * 0.22
		for rz in [-0.13, 0.13]:
			_part(n, Scenery3D._box(Vector3(0.035, 1.45, 0.035)), wood, Vector3(lx, 0.7, D * 0.35 + rz), Vector3(0, 0, lean))
		for k in 5:
			var y := 0.2 + k * 0.26
			_part(n, Scenery3D._box(Vector3(0.025, 0.025, 0.28)), wood, Vector3(lx - sin(lean) * (y - 0.7), y, D * 0.35))
	if night and lit:
		# A lantern on a bracket beside the door
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Color("#ffd080")
		glow.emission_enabled = true
		glow.emission = Color("#ffb050")
		glow.emission_energy_multiplier = 2.5
		_part(n, Scenery3D._box(Vector3(0.08, 0.11, 0.08)), glow, Vector3(W - I - 0.25, WALL_H * 0.72, front + 0.1))

## Split logs stacked against a wall, `length` long, ends out
static func _woodpile(n: Node3D, at: Vector3, length: float) -> void:
	var bark := Scenery3D._surface("bark", Color("#5a4030"))
	var cut := Scenery3D._surface("rings", Color("#b08a5a"))
	var rows := [[4, 0.06], [3, 0.165], [2, 0.27]]
	for row in rows:
		var count: int = row[0]
		var y: float = row[1]
		for k in count:
			var off := (k - (count - 1) / 2.0) * 0.12
			var log_m := CylinderMesh.new()
			log_m.top_radius = 0.055
			log_m.bottom_radius = 0.06
			log_m.height = length
			log_m.radial_segments = 10
			log_m.rings = 1
			_part(n, log_m, bark, at + Vector3(off * 0.35, y, 0), Vector3(PI / 2.0, 0, 0))
			var end := CylinderMesh.new()
			end.top_radius = 0.052
			end.bottom_radius = 0.052
			end.height = 0.01
			end.radial_segments = 10
			end.rings = 1
			_part(n, end, cut, at + Vector3(off * 0.35, y, length / 2.0 + 0.003), Vector3(PI / 2.0, 0, 0))
	# A little roof of boards over it
	_part(n, Scenery3D._box(Vector3(0.32, 0.03, length + 0.1)), Scenery3D._surface("planks", Color("#5a4632")),
		at + Vector3(0, 0.42, 0), Vector3(0, 0, 0.35 * signf(at.x)))

static func _smoke(at: Vector3, night: bool) -> CPUParticles3D:
	var p := Scenery3D._smoke(at, night)
	(p.mesh as QuadMesh).size = Vector2.ONE * 0.3
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.3
	p.gravity = Vector3(0.08, 0.01, 0.02)
	p.lifetime = 5.0
	return p

static func _part(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	return Scenery3D._part(parent, mesh, mat, at, rot)

# --- Past the edge -------------------------------------------------------------------

## The village going on past the map's edge: cottages to the north and on the
## flanks, with gardens, a haystack and fences between. Returns their lit doors.
static func _village(root: Node3D, map, g: Ground, rng: RandomNumberGenerator, night: bool, blocked: Array) -> Array:
	var doors: Array = []
	var homes: Array = []      # [x, z, cols, depth]
	var x := -9.0 + rng.randf_range(0.0, 1.5)
	while x < map.w + 6.0:
		var cols := rng.randi_range(3, 5)
		var depth := rng.randi_range(2, 3)
		homes.append([x, -1.6 - depth - rng.randf_range(0.0, 0.8), cols, depth])
		x += cols + rng.randf_range(2.2, 3.6)
	for side in [-1.0, 1.0]:
		var z := 1.0 + rng.randf_range(0.0, 1.0)
		while z < map.h - 1.0:
			var cols := rng.randi_range(2, 3)
			var depth := rng.randi_range(2, 3)
			var hx: float = (-1.8 - cols) if side < 0 else (map.w + 1.8)
			homes.append([hx + rng.randf_range(-0.6, 0.3) * side, z, cols, depth])
			z += depth + rng.randf_range(2.5, 4.0)
	for hm in homes:
		var hx: float = hm[0]
		var hz: float = hm[1]
		var cols: int = hm[2]
		var depth: int = hm[3]
		var rect := Rect2(hx, hz, cols, depth)
		if _road_in(g, rect.grow(0.6)) or rect.grow(0.3).intersects(Rect2(-0.2, -0.2, map.w + 0.4, map.h + 0.4)):
			continue
		var door := rng.randi_range(0, cols - 1)
		var built := _cottage(cols, depth, {"stone": rng.randf() < 0.15, "seed": rng.randi(), "doors": [[door, "D"]],
			"night": night, "free": {"w": true, "e": true, "s": true}})
		var node: Node3D = built.node
		node.position = Vector3(hx, 0, hz)
		node.rotation.y = rng.randf_range(-0.04, 0.04)
		root.add_child(node)
		for d in built.doors:
			doors.append(node.position + (d as Vector3))
		blocked.append(rect.grow(0.35))
		# A garden beside some of them, a haystack by another
		var roll := rng.randf()
		var gx := hx + cols + 0.35
		var garden := Rect2(gx, hz + 0.2, 1.5, depth - 0.2)
		if roll < 0.5 and not _road_in(g, garden.grow(0.3)) and not _overlaps(blocked, garden) and not garden.intersects(Rect2(0, 0, map.w, map.h)):
			_garden(root, garden, rng)
			blocked.append(garden.grow(0.15))
		elif roll < 0.7:
			var at := Vector2(hx - 0.7, hz + depth * 0.5)
			if not _road_in(g, Rect2(at - Vector2(0.6, 0.6), Vector2(1.2, 1.2))) and not _blocked(blocked, at.x, at.y) and not Rect2(-0.3, -0.3, map.w + 0.6, map.h + 0.6).has_point(at):
				_haystack(root, Vector3(at.x, 0, at.y))
				blocked.append(Rect2(at - Vector2(0.55, 0.55), Vector2(1.1, 1.1)))
	# A fence along the back of the gardens, behind the northern row
	_fence(root, Vector2(-10.0, -6.0), Vector2(map.w + 8.0, -6.0), rng, g)
	return doors

static func _overlaps(blocked: Array, r: Rect2) -> bool:
	for b in blocked:
		if (b as Rect2).intersects(r):
			return true
	return false

## Whether any of `r` lies on road
static func _road_in(g: Ground, r: Rect2) -> bool:
	var y := r.position.y
	while y <= r.end.y:
		var x := r.position.x
		while x <= r.end.x:
			if g.at(x, y).x > 0.05:
				return true
			x += 0.25
		y += 0.25
	return false

## A cottage garden: dug earth in rows, cabbages and beans, a wattle edge
static func _garden(root: Node3D, r: Rect2, rng: RandomNumberGenerator) -> void:
	var earth := Scenery3D._surface("cloth", Color("#4e3c2a"))
	_part(root, Scenery3D._box(Vector3(r.size.x, 0.04, r.size.y)), earth, Vector3(r.get_center().x, 0.01, r.get_center().y))
	var leaf := Stage3D._toon(Color("#4f6e34"))
	var pale := Stage3D._toon(Color("#7c9450"))
	var z := r.position.y + 0.18
	while z < r.end.y - 0.1:
		var x := r.position.x + 0.15
		while x < r.end.x - 0.1:
			_part(root, Scenery3D._blob(rng.randf_range(0.06, 0.085), 0.75, 10), leaf if rng.randf() < 0.6 else pale, Vector3(x, 0.06, z))
			x += 0.22
		z += 0.3
	var wattle := Scenery3D._surface("wood", Color("#6a5a40"))
	_part(root, Scenery3D._box(Vector3(r.size.x + 0.1, 0.16, 0.04)), wattle, Vector3(r.get_center().x, 0.08, r.end.y + 0.04))
	_part(root, Scenery3D._box(Vector3(0.04, 0.16, r.size.y)), wattle, Vector3(r.end.x + 0.04, 0.08, r.get_center().y))

static func _haystack(root: Node3D, at: Vector3) -> void:
	var hay := Scenery3D._surface("thatch", Color("#a88a4c"))
	var body := CylinderMesh.new()
	body.top_radius = 0.38
	body.bottom_radius = 0.45
	body.height = 0.5
	body.radial_segments = 20
	_part(root, body, hay, at + Vector3(0, 0.25, 0))
	_part(root, Scenery3D._cone(0.48, 0.55, 20), hay, at + Vector3(0, 0.77, 0))

## Posts and two rails from a to b on the ground, a gap here and there, the odd post leaning
static func _fence(root: Node3D, a: Vector2, b: Vector2, rng: RandomNumberGenerator, g: Ground) -> void:
	var wood := Scenery3D._surface("wood", Color("#6a5038"))
	var post := Scenery3D._box(Vector3(0.06, 0.6, 0.06))
	var total := a.distance_to(b)
	var dir := (b - a) / total
	var t := 0.0
	var prev := Vector3.INF
	while t <= total:
		var p2 := a + dir * t
		var p := Vector3(p2.x, 0, p2.y)
		t += rng.randf_range(1.0, 1.3)
		if g.at(p2.x, p2.y).x > 0.05:
			prev = Vector3.INF      # the road goes through
			continue
		var lean := rng.randf_range(-0.05, 0.05) + (0.25 if rng.randf() < 0.08 else 0.0)
		_part(root, post, wood, p + Vector3(0, 0.27, 0), Vector3(0, 0, lean))
		if prev != Vector3.INF and rng.randf() > 0.1:
			var mid := (prev + p) / 2.0
			var span := prev.distance_to(p)
			var yaw := atan2(-(p.z - prev.z), p.x - prev.x)
			for hgt in [0.22, 0.44]:
				_part(root, Scenery3D._box(Vector3(span + 0.06, 0.04, 0.03)), wood, mid + Vector3(0, hgt, 0), Vector3(0, yaw, rng.randf_range(-0.03, 0.03)))
		prev = p

## Open country past the edge: a field fence and a hedge to the north, bushes along
## the flanks, a few stumps, stones and a fallen log, a milestone where the road leaves
static func _country(root: Node3D, map, g: Ground, rng: RandomNumberGenerator, blocked: Array) -> void:
	_fence(root, Vector2(-12.0, -1.15), Vector2(map.w + 12.0, -1.15), rng, g)
	var bush := Foliage3D.crown("bush", [[Vector3(0, 0.26, 0), 0.42], [Vector3(0.34, 0.2, 0.1), 0.32],
		[Vector3(-0.3, 0.19, -0.08), 0.3]], 0.09, 110.0, 41)
	var tfs: Array = []
	var cols: Array = []
	for i in 70:
		var x := rng.randf_range(-9.0, map.w + 9.0)
		var z := rng.randf_range(-2.1, -1.5) if i < 45 else rng.randf_range(-0.5, map.h + 0.5)
		if i >= 45:
			x = rng.randf_range(-2.4, -0.9) if i % 2 == 0 else rng.randf_range(map.w + 0.9, map.w + 2.4)
		if g.at(x, z).x > 0.02:
			continue
		var s := rng.randf_range(0.45, 0.8)
		tfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.1), s)), Vector3(x, -0.03, z)))
		cols.append(Color(1, 1, 1).darkened(rng.randf_range(0.0, 0.25)).lerp(Color(0.8, 1.0, 0.75), rng.randf() * 0.5))
		blocked.append(Rect2(x - 0.3, z - 0.3, 0.6, 0.6))
	Scenery3D._leafy(root, bush, tfs, cols, Foliage3D.material(Foliage3D.BUSH, 0.02), true)
	var bark := Scenery3D._surface("bark", Color("#5a4030"))
	var cut := Scenery3D._surface("rings", Color("#b08a5a"))
	var stone := Scenery3D._surface("stone", Color("#7a766c"))
	var placed := 0
	for attempt in 40:
		if placed >= 6:
			break
		var x := rng.randf_range(-6.0, map.w + 6.0)
		var z := rng.randf_range(-4.5, -1.6)
		if x > -1.0 and x < map.w + 1.0 and z > -1.6:
			continue
		if g.at(x, z).x > 0.02 or _blocked(blocked, x, z):
			continue
		if placed % 3 == 0:
			var stump := CylinderMesh.new()
			stump.top_radius = 0.11
			stump.bottom_radius = 0.15
			stump.height = 0.18
			stump.radial_segments = 14
			_part(root, stump, bark, Vector3(x, 0.08, z))
			var top := CylinderMesh.new()
			top.top_radius = 0.1
			top.bottom_radius = 0.1
			top.height = 0.01
			top.radial_segments = 14
			_part(root, top, cut, Vector3(x, 0.175, z))
		else:
			_part(root, Scenery3D._blob(rng.randf_range(0.08, 0.16), 0.6, 10), stone, Vector3(x, 0.02, z), Vector3(0, rng.randf() * TAU, 0))
		placed += 1
	# A fallen log off one flank
	var log_m := CylinderMesh.new()
	log_m.top_radius = 0.09
	log_m.bottom_radius = 0.11
	log_m.height = 1.2
	log_m.radial_segments = 14
	_part(root, log_m, bark, Vector3(-2.2, 0.09, map.h - 1.6), Vector3(0, 0.5, PI / 2.0))
	blocked.append(Rect2(-2.9, map.h - 2.1, 1.4, 1.0))
	# A milestone by the road where it leaves the map
	for y in map.h:
		if g.at(-0.5, y + 0.5).x > 0.5 and g.at(-0.5, y - 0.5).x < 0.1:
			_part(root, Scenery3D._box(Vector3(0.16, 0.36, 0.1)), stone, Vector3(-0.9, 0.18, y - 0.35), Vector3(0, 0.2, 0.04))
			break

# --- Props --------------------------------------------------------------------

## A model for map tile `ch`, centred on its tile, or null if it has none
static func _prop(ch: String, x: int, y: int, rng: RandomNumberGenerator) -> Node3D:
	var ink := _ink(0.012)
	var seed_value := CharacterArt._h(x, y)
	match ch:
		"T":
			var t := Stage3D.leafy_tree(rng, 0.3)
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

## A part of a prop in one of Scenery3D's surfaces (wood by default), inked like the figures
static func _mesh(parent: Node3D, mesh: Mesh, color: String, at: Vector3, rot := Vector3.ZERO, ink: Material = null, kind := "wood") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _prop_mat(color, kind)
	if ink:
		mi.material_overlay = ink
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi

static var _inks: Dictionary = {}

## The figures' ink outline, thickened to read at the map camera's distance
## (the width is in the model's own units, so scaled-down models need more)
static func _ink(width: float) -> ShaderMaterial:
	if not _inks.has(width):
		var m := Figure3D._outline_mat().duplicate() as ShaderMaterial
		m.set_shader_parameter("width", width)
		_inks[width] = m
	return _inks[width]

static func _prop_mat(color: String, kind := "wood") -> Material:
	if kind == "flat":
		return Stage3D._toon(Color(color))
	return Scenery3D._surface(kind, Color(color))

static func _box(size: Vector3) -> Mesh:
	return Scenery3D._box(size)

static func _cyl(r_top: float, r_bottom: float, h: float, sides := 16) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	return c

## The brigands' broken cart: its bed tipped onto a snapped axle, one wheel off in the mud,
## a sack and a crate spilled beside it
static func _cart(ink: Material) -> Node3D:
	var n := Node3D.new()
	n.rotation.y = deg_to_rad(-12)
	var wood := "#7a5838"
	var dark := "#4e3826"
	var tilt := Vector3(0, 0, deg_to_rad(14))
	_mesh(n, _box(Vector3(1.05, 0.07, 0.62)), wood, Vector3(-0.05, 0.3, 0), tilt, ink, "planks")          # bed
	_mesh(n, _box(Vector3(1.05, 0.22, 0.05)), wood, Vector3(-0.07, 0.4, 0.3), tilt, ink, "planks")        # sides
	_mesh(n, _box(Vector3(1.05, 0.22, 0.05)), wood, Vector3(-0.07, 0.4, -0.3), tilt, ink, "planks")
	_mesh(n, _box(Vector3(0.05, 0.22, 0.62)), wood, Vector3(-0.56, 0.28, 0), tilt, ink, "planks")         # tailboard
	_mesh(n, _cyl(0.24, 0.24, 0.05, 24), dark, Vector3(-0.25, 0.24, 0.36), Vector3(PI / 2, 0, 0), ink)   # standing wheel
	_mesh(n, _cyl(0.24, 0.24, 0.05, 24), dark, Vector3(0.62, 0.03, -0.35), Vector3.ZERO, ink)   # wheel in the mud
	_mesh(n, _box(Vector3(0.8, 0.04, 0.04)), dark, Vector3(0.78, 0.2, 0.18), Vector3(0, 0.1, deg_to_rad(-22)), ink)   # shafts
	_mesh(n, _box(Vector3(0.8, 0.04, 0.04)), dark, Vector3(0.78, 0.2, -0.18), Vector3(0, -0.1, deg_to_rad(-22)), ink)
	var sack := Scenery3D._blob(0.12, 0.7, 14)
	_mesh(n, sack, "#b8a074", Vector3(-0.72, 0.06, 0.18), Vector3(0, 0, 0.4), null, "cloth")
	_mesh(n, sack, "#a89068", Vector3(-0.82, 0.05, -0.05), Vector3(0, 0.6, -0.2), null, "cloth")
	return n

static func _barrel(ink: Material) -> Node3D:
	var n := Node3D.new()
	_mesh(n, _cyl(0.2, 0.2, 0.6, 24), "#7c5634", Vector3(0, 0.3, 0), Vector3.ZERO, ink, "planks")
	_mesh(n, _cyl(0.225, 0.225, 0.3, 24), "#7c5634", Vector3(0, 0.3, 0), Vector3.ZERO, null, "planks")   # the bulge
	_mesh(n, _cyl(0.215, 0.215, 0.05, 24), "#4c4c54", Vector3(0, 0.1, 0), Vector3.ZERO, null, "flat")
	_mesh(n, _cyl(0.215, 0.215, 0.05, 24), "#4c4c54", Vector3(0, 0.5, 0), Vector3.ZERO, null, "flat")
	return n

static func _well(ink: Material) -> Node3D:
	var n := Node3D.new()
	_mesh(n, _cyl(0.42, 0.45, 0.45, 24), "#8e8880", Vector3(0, 0.22, 0), Vector3.ZERO, ink, "stone")
	_mesh(n, _cyl(0.32, 0.32, 0.02, 24), "#111820", Vector3(0, 0.455, 0), Vector3.ZERO, null, "flat")
	for side in [-1.0, 1.0]:
		_mesh(n, _box(Vector3(0.07, 1.0, 0.07)), "#6a4a30", Vector3(side * 0.36, 0.7, 0), Vector3.ZERO, ink)
	_mesh(n, _cyl(0.035, 0.035, 0.8, 12), "#6a4a30", Vector3(0, 1.05, 0), Vector3(0, 0, PI / 2), ink)
	_mesh(n, _cyl(0.07, 0.06, 0.12, 16), "#6a4a30", Vector3(0.1, 0.75, 0), Vector3.ZERO, ink, "planks")   # bucket
	_mesh(n, _box(Vector3(0.006, 0.3, 0.006)), "#9a8a6a", Vector3(0.1, 0.92, 0), Vector3.ZERO, null, "flat")  # rope
	_mesh(n, _cyl(0.0, 0.62, 0.45, 20), "#a8844a", Vector3(0, 1.38, 0), Vector3.ZERO, ink, "thatch")        # thatch cap
	return n

## A fresh grave: a mound of turned earth and a wooden cross; on some, a few
## flowers laid down, and a spade left standing in one
static func _grave(ink: Material, seed_value: int) -> Node3D:
	var n := Node3D.new()
	n.rotation.y = deg_to_rad(float(seed_value % 21) - 10.0)
	var mound := SphereMesh.new()
	mound.radius = 0.34
	mound.height = 0.24
	mound.radial_segments = 20
	mound.rings = 8
	var m := _mesh(n, mound, "#5c4632", Vector3(0, 0.0, 0.05), Vector3.ZERO, null, "cloth")
	m.scale = Vector3(0.8, 1, 1.25)
	_mesh(n, _box(Vector3(0.06, 0.62, 0.06)), "#7a6046", Vector3(0, 0.31, -0.25), Vector3.ZERO, ink)
	_mesh(n, _box(Vector3(0.34, 0.06, 0.06)), "#7a6046", Vector3(0, 0.47, -0.25), Vector3.ZERO, ink)
	if seed_value % 3 == 0:
		for k in 3:
			_mesh(n, Scenery3D._blob(0.025, 0.7, 6), ["#e8e2d0", "#c87060", "#d8b848"][k], Vector3(-0.05 + k * 0.05, 0.11, 0.05 + k * 0.03), Vector3.ZERO, null, "flat")
	elif seed_value % 3 == 1:
		_mesh(n, _box(Vector3(0.03, 0.42, 0.03)), "#6a5038", Vector3(0.24, 0.2, 0.25), Vector3(0.15, 0, -0.2), ink)
		_mesh(n, _box(Vector3(0.12, 0.14, 0.015)), "#5a5a60", Vector3(0.27, 0.04, 0.27), Vector3(0.15, 0, -0.2), ink, "flat")
	return n

static func _crates(ink: Material, seed_value: int) -> Node3D:
	var n := Node3D.new()
	n.rotation.y = deg_to_rad(float(seed_value % 31) - 15.0)
	_mesh(n, _box(Vector3(0.42, 0.38, 0.42)), "#8a6a44", Vector3(-0.1, 0.19, 0.05), Vector3.ZERO, ink, "planks")
	_mesh(n, _box(Vector3(0.36, 0.32, 0.36)), "#7a5c3a", Vector3(0.22, 0.16, -0.12), Vector3(0, 0.4, 0), ink, "planks")
	if seed_value % 2 == 0:
		_mesh(n, _box(Vector3(0.32, 0.3, 0.32)), "#957350", Vector3(-0.06, 0.53, 0.02), Vector3(0, 0.25, 0), ink, "planks")
	return n
