extends SceneTree
func _initialize():
	for f in ["UAL1_Standard", "UAL2_Standard"]:
		var root: Node = (load("res://assets/models/ual/%s.glb" % f) as PackedScene).instantiate()
		print("== ", f)
		for n in root.find_children("*", "", true, false):
			if n is MeshInstance3D: print("mesh ", n.name, " skin=", n.skin != null, " aabb=", n.get_aabb())
			if n is Skeleton3D and f == "UAL1_Standard":
				var sk: Skeleton3D = n
				for b in sk.get_bone_count():
					print("bone ", b, " ", sk.get_bone_name(b), " parent=", sk.get_bone_parent(b), " gpos=", sk.get_bone_global_rest(b).origin)
				print("skel xf ", sk.global_transform if sk.is_inside_tree() else sk.transform)
		var ap: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0]
		var names := []
		for a in ap.get_animation_list(): names.append("%s(%.2f)" % [a, ap.get_animation(a).length])
		print("anims ", ", ".join(names))
		root.free()
	quit()
