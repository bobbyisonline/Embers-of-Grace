extends Node3D
func _ready():
	var ual: Node3D = (load("res://assets/models/ual/UAL2_Standard.glb") as PackedScene).instantiate()
	add_child(ual)
	var u1: Node3D = (load("res://assets/models/ual/UAL1_Standard.glb") as PackedScene).instantiate()
	add_child(u1)
	for pair in [[ual, ["Sword_Regular_A", "Sword_Regular_A_Rec", "Sword_Regular_B", "Sword_Regular_C", "Sword_Heavy_Combo", "Sword_Block", "Hit_Knockback"]], [u1, ["Sword_Attack", "Hit_Chest", "Roll", "Death01"]]]:
		var root: Node3D = pair[0]
		var sk: Skeleton3D = root.find_child("Skeleton3D", true, false)
		var ap: AnimationPlayer = root.find_child("AnimationPlayer", true, false)
		var hb := sk.find_bone("hand_r")
		var pb := sk.find_bone("pelvis")
		for clip in pair[1]:
			var a := ap.get_animation(clip)
			var line := []
			var t := 0.0
			ap.play(clip)
			while t <= a.length + 0.001:
				ap.seek(t, true)
				var h := sk.get_bone_global_pose(hb).origin
				var p := sk.get_bone_global_pose(pb).origin
				line.append("%.2f:z%.2f,y%.2f" % [t, h.z, h.y])
				t += 1.0 / 15.0
			print(clip, " len=", a.length, "  pelvis_end=", sk.get_bone_global_pose(pb).origin, "\n  ", " ".join(line))
	get_tree().quit()
