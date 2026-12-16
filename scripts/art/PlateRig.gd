class_name PlateRig
extends RefCounted

## Fits the Universal Animation Library's skeleton (Quaternius, CC0; assets/models/ual)
## inside a sculpted suit that came without one, so the library's clips can drive it.
##
## A suit is modelled standing in an A-pose at its own proportions. The fit keeps every
## bone's rest orientation (the clips are rotations from those) but changes bone lengths
## so the joints fall where the suit's are, measured at a height of 1.83 m, the
## skeleton's own. Then `pose_to_suit` bends the T-posed skeleton into the suit's stance;
## that pose is what the suit's vertices are bound in. tools/bake_plate_rig.gd bakes the
## weights; this file is shared with the figure that wears the result at run time.

const HEIGHT := 1.83

## Joint targets for the helmeted plate suit (knight-breastplate.glb), right side; the
## left mirrors x. Measured from the mesh's cross-sections (see bake_plate_rig.gd).
const JOINTS := {
	"lowerarm": Vector3(-0.31, 1.10, -0.04),
	"hand": Vector3(-0.29, 0.81, 0.03),
	"calf": Vector3(-0.12, 0.49, 0.0),
	"foot": Vector3(-0.145, 0.10, -0.03),
}
## Bone chains fitted to those joints: each bone runs from its joint to the next's
const CHAINS := [["upperarm", "lowerarm", "hand"], ["thigh", "calf", "foot"]]

## Set the skeleton's rest to the suit's proportions (the T-pose, longer or shorter limbs)
static func fit(sk: Skeleton3D) -> void:
	for side in ["l", "r"]:
		for chain in CHAINS:
			for i in range(1, chain.size()):
				var b := sk.find_bone("%s_%s" % [chain[i], side])
				var length := _joint(sk, chain[i - 1], side).distance_to(_joint(sk, chain[i], side))
				var rest := sk.get_bone_rest(b)
				rest.origin = rest.origin.normalized() * length
				sk.set_bone_rest(b, rest)
	sk.reset_bone_poses()

## Where a joint of the suit is (a bone with no target keeps the skeleton's own place;
## the fit runs root to tip, so a chain's earlier joints are already in place)
static func _joint(sk: Skeleton3D, name: String, side: String) -> Vector3:
	if JOINTS.has(name):
		var j: Vector3 = JOINTS[name]
		return Vector3(-j.x if side == "l" else j.x, j.y, j.z)
	return sk.get_bone_global_rest(sk.find_bone("%s_%s" % [name, side])).origin

## Bend the fitted skeleton's arms and legs to the suit's stance (sets bone poses)
static func pose_to_suit(sk: Skeleton3D) -> void:
	sk.reset_bone_poses()
	for side in ["l", "r"]:
		for chain in CHAINS:
			for i in range(chain.size() - 1):
				var b := sk.find_bone("%s_%s" % [chain[i], side])
				var g := sk.get_bone_global_pose(b)
				var child := sk.find_bone("%s_%s" % [chain[i + 1], side])
				var now: Vector3 = (sk.get_bone_global_pose(child).origin - g.origin).normalized()
				var want: Vector3 = (_joint(sk, chain[i + 1], side) - g.origin).normalized()
				var turn := Basis(Quaternion(now, want))
				var parent_g := sk.get_bone_global_pose(sk.get_bone_parent(b))
				var local := parent_g.basis.inverse() * turn * g.basis
				sk.set_bone_pose_rotation(b, local.get_rotation_quaternion())
