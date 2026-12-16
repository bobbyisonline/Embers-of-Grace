extends SceneTree
func _initialize():
	var root: Node = (load("res://assets/models/ual/UAL1_Standard.glb") as PackedScene).instantiate()
	for n in root.find_children("*", "", true, false): print("node ", root.get_path_to(n), " ", n.get_class(), " ", (n as Node3D).transform.basis.get_scale() if n is Node3D else Vector3.ZERO)
	var ap: AnimationPlayer = root.find_children("*", "AnimationPlayer", true, false)[0]
	print("ap root ", ap.root_node)
	var a := ap.get_animation("Sword_Attack")
	var kinds := {}
	for t in a.get_track_count():
		var key := "%d" % a.track_get_type(t)
		kinds[key] = kinds.get(key, 0) + 1
		if t < 6: print("track ", a.track_get_path(t), " type ", a.track_get_type(t))
	print(kinds)
	var hb := (root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D)
	var b := hb.find_bone("hand_r")
	print("hand_r global rest basis ", hb.get_bone_global_rest(b).basis)
	root.free(); quit()
