extends RefCounted

## Aldric's dialogue portrait. His in-game suit is a closed helm, and as the lead he should
## look like no one else in the cast, so the portrait is the realistic MakeHuman head in
## assets/models/aldric_head (the stylised kit heads are everyone else's), bareheaded on his
## plate pauldrons and gorget. Its skin texture is weathered here (a tan, age lines, bags under
## the eyes, an old scar), grey is worked into the hair, and the beard is real geometry (the
## kit's beard mesh, fitted and recoloured) rather than paint. Used by portrait_bake.gd.

const HEAD := "res://assets/models/aldric_head/"
const SUIT := "res://assets/models/aldric_armour/knight-pauldrons.glb"
const BEARD := "res://assets/models/quaternius/hair/Hair_Beard.gltf"
const SUIT_S := 4.95
const SUIT_Z := 0.035
const CUT := 1.62                  # body triangles below this are dropped: head and neck only
## The kit beard, fitted to this head: scale (x, y, z) and where it sits
const BEARD_TOP := 1.715            # beard weight fades in below this height

# The face on the 2048 px skin texture lies on its side: the nose tip is at NOSE, "down the
# face" runs along +x and "across it" along y. Everything below is in that frame (a, b), in px.
const NOSE := Vector2(1797.0, 1050.0)

## Head, hair, eyes, brows, beard and the pauldron suit, facing +X, standing on the origin.
## Returns the node and where to aim.
static func build() -> Dictionary:
	var root := Node3D.new()
	var src: ArrayMesh = load(HEAD + "aldric.obj")
	var mesh := ArrayMesh.new()
	for i in src.get_surface_count():
		var arr := src.surface_get_arrays(i)
		var mat := src.surface_get_material(i)
		var nm: String = mat.resource_name if mat else ""
		if not ("long01" in nm or "Eye" in nm or "eyebrow" in nm):
			arr = _cut(arr)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(i, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	root.add_child(mi)
	var top := mesh.get_aabb().end.y
	var skin_arr: Array = []
	for i in mesh.get_surface_count():
		var m := mesh.surface_get_material(i)
		var nm: String = m.resource_name if m else ""
		if "long01" in nm:
			mi.set_surface_override_material(i, _hair())
		elif "eyebrow" in nm:
			var b := _mat("eyebrow001.png", 1)
			b.albedo_color = Color(0.5, 0.45, 0.42)
			mi.set_surface_override_material(i, b)
		elif "Eye" in nm:
			mi.set_surface_override_material(i, _mat("grey_eye.png", 2))
		else:
			skin_arr = mesh.surface_get_arrays(i)
			var sk := StandardMaterial3D.new()
			sk.albedo_texture = _skin()
			sk.albedo_color = Color(0.95, 0.88, 0.82)
			sk.roughness = 0.75
			sk.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			sk.subsurf_scatter_enabled = true
			sk.subsurf_scatter_strength = 0.3
			mi.set_surface_override_material(i, sk)
	if not skin_arr.is_empty():
		root.add_child(_beard(skin_arr))
	var suit: Node3D = (load(SUIT) as PackedScene).instantiate()
	suit.scale = Vector3.ONE * SUIT_S
	suit.position = Vector3(0, 0, SUIT_Z)
	root.add_child(suit)
	_weather(suit)
	root.rotation.y = PI / 2.0                 # the head looks along +Z: turn it to +X
	return {"node": root, "aim": root.transform * Vector3(0, top - 0.17, 0)}

## Beard weight (0..1) at a head-space point: the jaw and chin, cheeks up to the cheekbone, and a
## moustache under the nose, with a gap left for the mouth.
static func _bw(v: Vector3) -> float:
	var ax := absf(v.x)
	if v.z < 0.0 or ax > 0.082:
		return 0.0
	var w := 0.0
	w = maxf(w, smoothstep(BEARD_TOP - 0.02, BEARD_TOP - 0.045, v.y))               # jaw and chin
	w = maxf(w, smoothstep(0.075, 0.05, ax) * smoothstep(1.712, 1.703, v.y) * smoothstep(1.692, 1.697, v.y))  # moustache
	w = maxf(w, smoothstep(0.03, 0.05, ax) * smoothstep(1.696, 1.680, v.y))         # cheeks
	var gap := smoothstep(0.030, 0.024, ax) * smoothstep(1.694, 1.690, v.y) * smoothstep(1.676, 1.682, v.y)
	return clampf(w - gap, 0.0, 1.0) * smoothstep(0.0, 0.03, v.z)

## A beard shell made from the head's own triangles, pushed out along the normals, so it hugs the face.
static func _beard(skin: Array) -> MeshInstance3D:
	var vs: PackedVector3Array = skin[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = skin[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = skin[Mesh.ARRAY_INDEX]
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	var oc := PackedColorArray()
	for t in range(0, idx.size(), 3):
		var ok := true
		for k in 3:
			if _bw(vs[idx[t + k]]) <= 0.02:
				ok = false
		if not ok:
			continue
		for k in 3:
			var v := vs[idx[t + k]]
			var n := ns[idx[t + k]]
			var w := _bw(v)
			var f := _vn(v.x * 900.0, v.y * 900.0, 1.0, 7)
			var hang := smoothstep(1.675, 1.640, v.y)
			ov.append(v + n * (0.003 + 0.010 * w * (0.5 + f)) + Vector3(0, -0.012 * hang * (0.6 + f), 0.012 * hang))
			on.append(n)
			var g := 0.07 + 0.10 * f + (0.22 if _vn(v.x * 500.0, v.y * 500.0, 1.0, 3) > 0.72 else 0.0)
			g = clampf(g, 0.0, 0.5)
			oc.append(Color(g * 1.15, g * 0.97, g * 0.85))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = ov
	arr[Mesh.ARRAY_NORMAL] = on
	arr[Mesh.ARRAY_COLOR] = oc
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.vertex_color_is_srgb = true
	bm.albedo_color = Color(1, 1, 1)
	bm.roughness = 0.95
	m.surface_set_material(0, bm)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	return mi

static func _cut(arr: Array) -> Array:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx.resize(vs.size())
		for i in vs.size():
			idx[i] = i
	var keep := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if vs[idx[t]].y > CUT or vs[idx[t + 1]].y > CUT or vs[idx[t + 2]].y > CUT:
			keep.append(idx[t])
			keep.append(idx[t + 1])
			keep.append(idx[t + 2])
	arr[Mesh.ARRAY_INDEX] = keep
	return arr

static func _mat(tex: String, alpha: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(HEAD + "textures/" + tex)
	m.roughness = 0.6
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if alpha == 1:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	elif alpha == 2:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.4
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## Dull the showroom polish: worn, field-used plate
static func _weather(n: Node) -> void:
	for node in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D:
				var w: StandardMaterial3D = m.duplicate()
				w.roughness = 0.5
				w.metallic = minf(w.metallic, 0.75)
				w.albedo_color = Color(0.8, 0.77, 0.74)
				mi.set_surface_override_material(i, w)

# --- Hair ---------------------------------------------------------------------

static func _hair() -> StandardMaterial3D:
	var m := _mat("long01_diffuse.png", 2)
	var img: Image = (load(HEAD + "textures/long01_diffuse.png") as Texture2D).get_image()
	img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(1024, 1024, Image.INTERPOLATE_BILINEAR)        # the loop below is per pixel
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.05:
				continue
			# Grey strands, a few bolder
			var strand := _h(floori(x / 2.0), 3)
			var w := 0.0
			if strand > 0.82:
				w = 0.75
			elif strand > 0.68:
				w = 0.3
			if w > 0.0:
				img.set_pixel(x, y, c.lerp(Color(0.66, 0.76, 0.84), w))
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.albedo_color = Color(0.5, 0.42, 0.36)
	m.roughness = 0.85
	return m

# --- Skin ---------------------------------------------------------------------

static func _h(n: int, seed: int) -> float:
	return fposmod(sin(float(n) * 12.9898 + float(seed) * 78.233) * 43758.5453, 1.0)

static func _h2(x: int, y: int, seed: int) -> float:
	return fposmod(sin(float(x) * 12.9898 + float(y) * 78.233 + float(seed) * 37.719) * 43758.5453, 1.0)

## Smooth value noise, features `cell` px across
static func _vn(x: float, y: float, cell: float, seed: int) -> float:
	var fx := x / cell
	var fy := y / cell
	var ix := floori(fx)
	var iy := floori(fy)
	var tx := smoothstep(0.0, 1.0, fx - ix)
	var ty := smoothstep(0.0, 1.0, fy - iy)
	var a := _h2(ix, iy, seed)
	var b := _h2(ix + 1, iy, seed)
	var c := _h2(ix, iy + 1, seed)
	var d := _h2(ix + 1, iy + 1, seed)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)

static func _skin() -> ImageTexture:
	var img: Image = (load(HEAD + "textures/middleage_lightskinned_male_diffuse.png") as Texture2D).get_image()
	img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var dark := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RF)   # lines and shadow, 0..1
	var pale := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RF)   # the scar
	var x0 := 1500
	var x1 := 2047
	var y0 := 700
	var y1 := 1400

	for sgn in [-1.0, 1.0]:
		# Forehead creases, three of them, arched
		for k in 3:
			_stroke(dark, _arc(-195.0 + 28.0 * k, sgn, 170.0), 2.6, 0.5 - 0.06 * k)
		# Crow's feet from the outer corner of each eye
		for e in [[-104.0, 170.0], [-82.0, 178.0], [-58.0, 168.0]]:
			_stroke(dark, [_p(-84.0, sgn * 118.0), _p(e[0], sgn * e[1])], 2.2, 0.42)
		# Nasolabial folds, nose wing to mouth corner
		_stroke(dark, [_p(-6.0, sgn * 56.0), _p(38.0, sgn * 84.0), _p(96.0, sgn * 108.0)], 3.4, 0.5)
		# Bags under the eyes
		_blob(dark, _p(-48.0, sgn * 68.0), 16.0, 52.0, 0.5)
		_stroke(dark, [_p(-40.0, sgn * 30.0), _p(-34.0, sgn * 70.0), _p(-44.0, sgn * 118.0)], 2.4, 0.36)
		# Brow furrow
		_stroke(dark, [_p(-142.0, sgn * 11.0), _p(-104.0, sgn * 9.0)], 2.6, 0.5)
	# A scar down one cheek, a pale seam with stitch marks
	var scar := [_p(-48.0, 168.0), _p(-4.0, 186.0), _p(52.0, 200.0), _p(96.0, 204.0)]
	_stroke(pale, scar, 2.8, 0.95)
	for t in [[-30.0, 176.0], [0.0, 188.0], [28.0, 195.0], [60.0, 201.0]]:
		_stroke(pale, [_p(t[0] - 7.0, t[1] - 9.0), _p(t[0] + 7.0, t[1] + 9.0)], 1.5, 0.55)

	# The whole face island (ears and the neck's flaps included) goes a sun-worn tan
	for y in range(330, 1660):
		for x in range(1230, 2048):
			var c := img.get_pixel(x, y)
			if c.a > 0.5 and (y < y0 or y >= y1 or x < x0):
				var w := 0.9 + 0.2 * _vn(x, y, 60.0, 32)
				img.set_pixel(x, y, Color(c.r * 0.88 * w, c.g * 0.74 * w, c.b * 0.64 * w))
	# The neck, on the body's part of the sheet
	for y in range(0, 420):
		for x in range(250, 1450):
			var c := img.get_pixel(x, y)
			if c.a > 0.5:
				var w := 0.85 + 0.3 * _vn(x, y, 60.0, 31)
				img.set_pixel(x, y, Color(c.r * 0.74 * w, c.g * 0.56 * w, c.b * 0.46 * w))
	var shadow := Color("#3a2c22")
	var scar_c := Color("#d9a89a")
	for y in range(y0, y1):
		for x in range(x0, x1):
			var a := float(x) - NOSE.x
			var b := float(y) - NOSE.y
			var ab := absf(b)
			var c := img.get_pixel(x, y)
			# Sun and wind: tan, ruddy cheeks and nose, blotchy
			var blot := _vn(x, y, 55.0, 2)
			c = Color(c.r * 0.88, c.g * 0.74, c.b * 0.64)
			var cheek := exp(-(pow((a - 8.0) / 80.0, 2) + pow((ab - 140.0) / 70.0, 2)))
			var nose := exp(-(pow(a / 26.0, 2) + pow(b / 26.0, 2)))
			c = c.lerp(c * Color(1.0, 0.8, 0.74), clampf(cheek * 0.8 + nose * 0.7, 0.0, 1.0) * (0.6 + 0.4 * blot))
			# Under the beard: the skin goes dark, smooth, and softens out into stubble shadow
			var top := lerpf(20.0, -66.0, smoothstep(40.0, 175.0, ab))
			if ab > 215.0:
				top = lerpf(top, -175.0, smoothstep(215.0, 270.0, ab))
			var edge := (_vn(x, y, 22.0, 5) - 0.5) * 46.0
			var k := smoothstep(-40.0, 40.0, (a - top) + edge)
			if a > 48.0 and a < 100.0:
				k *= 1.0 - (1.0 - smoothstep(34.0, 58.0, ab)) * (1.0 - smoothstep(48.0, 62.0, a)) * smoothstep(100.0, 82.0, a)
			c = c.lerp(shadow, k * 0.55)
			var dk := dark.get_pixel(x, y).r
			if dk > 0.0:
				c = c.lerp(Color(c.r * 0.52, c.g * 0.42, c.b * 0.42), clampf(dk, 0.0, 0.85))
			var pl := pale.get_pixel(x, y).r
			if pl > 0.0:
				c = c.lerp(scar_c, clampf(pl, 0.0, 0.95))
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

static func _p(a: float, b: float) -> Vector2:
	return Vector2(NOSE.x + a, NOSE.y + b)

## A forehead crease at height a0: arched, across the half of the face at side `sgn`
static func _arc(a0: float, sgn: float, half: float) -> Array:
	var pts: Array = []
	for i in range(0, 9):
		var b := half * float(i) / 8.0
		pts.append(_p(a0 + 0.0009 * b * b - 6.0 * (1.0 - float(i) / 8.0), sgn * b))
	return pts

## Stamp a soft line along a polyline: radius r px, strength s
static func _stroke(img: Image, pts: Array, r: float, s: float) -> void:
	for i in pts.size() - 1:
		var p: Vector2 = pts[i]
		var q: Vector2 = pts[i + 1]
		var steps := maxi(2, int(p.distance_to(q)))
		for j in steps + 1:
			var t := float(j) / steps
			var c := p.lerp(q, t)
			var taper := 1.0 - 0.5 * absf(t - 0.5) * 2.0
			var wob := 0.65 + 0.35 * _h2(int(c.x) / 4, int(c.y) / 4, 21)
			_stamp(img, c, r, s * (0.55 + 0.45 * taper) * wob)

static func _blob(img: Image, c: Vector2, ra: float, rb: float, s: float) -> void:
	for y in range(int(c.y - rb * 1.4), int(c.y + rb * 1.4)):
		for x in range(int(c.x - ra * 1.4), int(c.x + ra * 1.4)):
			var d := pow((x - c.x) / ra, 2) + pow((y - c.y) / rb, 2)
			if d < 1.96:
				var v := s * exp(-d * 1.5)
				img.set_pixel(x, y, Color(maxf(img.get_pixel(x, y).r, v), 0, 0))

static func _stamp(img: Image, c: Vector2, r: float, s: float) -> void:
	var ir := int(ceil(r * 1.6))
	for dy in range(-ir, ir + 1):
		for dx in range(-ir, ir + 1):
			var d := (dx * dx + dy * dy) / (r * r)
			if d < 2.5:
				var x := int(c.x) + dx
				var y := int(c.y) + dy
				var v := s * exp(-d * 1.2)
				if v > img.get_pixel(x, y).r:
					img.set_pixel(x, y, Color(v, 0, 0))
