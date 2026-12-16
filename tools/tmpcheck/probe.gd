extends Node3D
const OUT := "user://tmpcheck/s3d_view/"
func _ready():
	DirAccess.make_dir_recursive_absolute(OUT)
	var env := WorldEnvironment.new(); env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color("#2a2a30")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(0.5,0.5,0.55)
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	add_child(env)
	var sun := DirectionalLight3D.new(); sun.light_energy = 1.5; add_child(sun); sun.look_at_from_position(Vector3(3, 4, 4), Vector3.ZERO)
	var cam := Camera3D.new(); add_child(cam)
	for f in ["knight-breastplate", "knight-breastplate-legendary", "knight-pauldrons", "knight-gauntlets", "steel-greaves", "medieval-longsword"]:
		var n: Node3D = load("res://assets/models/aldric_armour/%s.glb" % f).instantiate()
		add_child(n)
		var ab := AABB(); var first := true; var tris := 0
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var a: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).mesh.get_aabb()
			ab = a if first else ab.merge(a); first = false
			for si in mi.mesh.get_surface_count():
				tris += (mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		print(f, " aabb ", ab, " tris ", tris, " meshes ", n.find_children("*", "MeshInstance3D", true, false).size())
		var c := ab.get_center(); var r := ab.size.length()
		cam.position = c + Vector3(0.5, 0.25, 1.0).normalized() * r * 1.3; cam.look_at(c); cam.fov = 40
		await get_tree().process_frame; await get_tree().process_frame; await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(OUT + f + ".png")
		n.queue_free()
		await get_tree().process_frame
	get_tree().quit()
