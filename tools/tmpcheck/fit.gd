extends Node3D
## Temporary: Aldric in armour for sign-off.
const OUT := "user://tmpcheck/aldric/fit"
func _mat(tex: String, alpha: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/models/aldric_head/textures/" + tex)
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
## Weather the MakeHuman skin: a short dark beard over jaw, chin and lip, and a sun-worn tone
func _bearded(src: String) -> ImageTexture:
	var img: Image = (load(src) as Texture2D).get_image()
	img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var hgt := img.get_height()
	var beard := Color("#2b1f17")
	var rng := RandomNumberGenerator.new(); rng.seed = 7
	for y in range(int(hgt * 0.22), int(hgt * 0.83)):
		var v := float(y) / hgt
		for x in range(int(w * 0.84), w):
			var u := float(x) / w
			var d := pow((u - 0.95) / 0.085, 2) + pow((v - 0.525) / 0.3, 2)
			var k := smoothstep(1.0, 0.45, d)
			var dn := pow((u - 0.868) / 0.016, 2) + pow((v - 0.52) / 0.036, 2)
			k *= smoothstep(0.6, 1.5, dn)
			var dl := pow((u - 0.911) / 0.011, 2) + pow((v - 0.528) / 0.038, 2)
			k *= lerpf(0.15, 1.0, smoothstep(0.6, 1.4, dl))
			if k <= 0.0: continue
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, c.lerp(beard, k * (0.45 + 0.4 * rng.randf())))
	return ImageTexture.create_from_image(img)

const CUT := 1.62
const SUIT_S := 4.95
const SUIT_Y := 0.0
const SUIT_Z := 0.035
## Drop body triangles wholly below the neck so only head and neck remain under the armour
func _cut(arr: Array) -> Array:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx.resize(vs.size())
		for i in vs.size(): idx[i] = i
	var keep := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if vs[idx[t]].y > CUT or vs[idx[t + 1]].y > CUT or vs[idx[t + 2]].y > CUT:
			keep.append(idx[t]); keep.append(idx[t + 1]); keep.append(idx[t + 2])
	arr[Mesh.ARRAY_INDEX] = keep
	return arr

func _ready():

	var env := WorldEnvironment.new(); env.environment = Environment.new()
	var sky := Sky.new(); var psm := ProceduralSkyMaterial.new(); sky.sky_material = psm; env.environment.sky = sky
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color("#2a2a30")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.ssao_enabled = true
	add_child(env)
	var sun := DirectionalLight3D.new(); sun.light_color = Color(1, 0.88, 0.7); sun.light_energy = 1.6; sun.shadow_enabled = true; add_child(sun); sun.look_at_from_position(Vector3(3, 4, 4), Vector3(0, 1.5, 0))
	var rim := DirectionalLight3D.new(); rim.light_color = Color(0.6, 0.7, 1.0); rim.light_energy = 0.8; add_child(rim); rim.look_at_from_position(Vector3(-3, 2, -3), Vector3(0, 1.5, 0))
	var mi := MeshInstance3D.new()
	var src_mesh: ArrayMesh = load("res://assets/models/aldric_head/aldric.obj")
	var mesh := ArrayMesh.new()
	for i in src_mesh.get_surface_count():
		var a := src_mesh.surface_get_arrays(i)
		var m0 := src_mesh.surface_get_material(i)
		var nm0: String = m0.resource_name if m0 else ""
		if not ("long01" in nm0 or "Eye" in nm0 or "eyebrow" in nm0): a = _cut(a)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(i, m0)
	mi.mesh = mesh
	add_child(mi)
	var helm := OS.get_environment("HELM")
	mi.visible = helm == ""
	for i in mesh.get_surface_count():
		var n: String = mesh.surface_get_name(i) if mesh is ArrayMesh else ""
		var mat_old := mesh.surface_get_material(i)
		var nm: String = n + " " + (mat_old.resource_name if mat_old else "")
		print("surface ", i, " ", nm)
		if "long01" in nm:
			var hm := _mat("long01_diffuse.png", 2)
			hm.albedo_color = Color(0.32, 0.24, 0.19)
			hm.roughness = 0.8
			mi.set_surface_override_material(i, hm)
		elif "eyebrow" in nm:
			var bm := _mat("eyebrow001.png", 1)
			bm.albedo_color = Color(0.45, 0.35, 0.3)
			mi.set_surface_override_material(i, bm)
		elif "Eye" in nm: mi.set_surface_override_material(i, _mat("grey_eye.png", 2))
		else:
			var sk := _mat("middleage_lightskinned_male_diffuse.png", 0)
			sk.albedo_texture = _bearded("res://assets/models/aldric_head/textures/middleage_lightskinned_male_diffuse.png")
			sk.albedo_color = Color(0.88, 0.8, 0.74)
			sk.roughness = 0.72
			sk.subsurf_scatter_enabled = true; sk.subsurf_scatter_strength = 0.3
			mi.set_surface_override_material(i, sk)
	var suit: Node3D = (load("res://assets/models/aldric_armour/%s.glb" % (helm if helm != "" else "knight-pauldrons")) as PackedScene).instantiate()
	suit.scale = Vector3.ONE * (SUIT_S if helm == "" else 3.42)
	suit.position = Vector3(0, SUIT_Y, SUIT_Z if helm == "" else 0.0)
	add_child(suit)
	# _weather(suit)
	var sword: Node3D = (load("res://assets/models/aldric_armour/medieval-longsword.glb") as PackedScene).instantiate()
	sword.position = Vector3(0.55, 0, 0.25)
	add_child(sword)
	var ground := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(8, 8); ground.mesh = pm
	var gm := StandardMaterial3D.new(); gm.albedo_color = Color("#4a4438"); gm.roughness = 1.0; ground.material_override = gm; add_child(ground)
	var aabb := mesh.get_aabb()
	print("aabb ", aabb)
	var top := aabb.end.y
	var cam := Camera3D.new(); add_child(cam)
	var shots := [["_face", Vector3(0.35, top - 0.12, 0.55), Vector3(0, top - 0.14, 0), 30.0],
		["_side", Vector3(0.7, top - 0.12, 0.05), Vector3(0, top - 0.14, 0), 30.0],
		["_body", Vector3(1.4, 1.3, 3.4), Vector3(0, 0.95, 0), 40.0],
		["_front", Vector3(0, 1.0, 3.6), Vector3(0, 0.95, 0), 38.0],
		["_profile", Vector3(3.6, 1.0, 0), Vector3(0, 0.95, 0), 38.0],
		["_back", Vector3(-1.2, 1.3, -3.4), Vector3(0, 0.95, 0), 40.0]]
	for s in shots:
		cam.position = s[1]; cam.look_at(s[2]); cam.fov = s[3]
		await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(OUT + helm + s[0] + ".png")
	get_tree().quit()

## Dull the showroom polish: worn, field-used plate
func _weather(n: Node):
	for node in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D:
				var w: StandardMaterial3D = m.duplicate()
				w.roughness = 0.55
				w.albedo_color = Color(0.72, 0.7, 0.68)
				mi.set_surface_override_material(i, w)
