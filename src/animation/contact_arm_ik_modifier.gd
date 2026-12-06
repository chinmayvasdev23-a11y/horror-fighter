class_name ContactArmIKModifier
extends SkeletonModifier3D
# Two-bone arm IK toward a world point (S3.7e, TD 8.5): the pair coordinator
# uses it for a special's contact, the attacker's weapon arm reaching for a
# socket of the victim. Solved with TwoBoneIK (the solver the giant legs use)
# in skeleton space; the elbow bends toward `pole_direction` (skeleton space,
# down and back by default). The modifier's influence blends it in and out.
# Without a target node, or with a bone missing, the arm stays as animated.

@export var root_bone: String = "upper_arm_r"
@export var middle_bone: String = "forearm_r"
@export var end_bone: String = "hand_r"
@export var pole_direction: Vector3 = Vector3(0.4, -1.0, 0.6)
# The point the end bone reaches for, followed every update.
var target: Node3D = null


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or not is_instance_valid(target) or not target.is_inside_tree():
		return
	var upper: int = skeleton.find_bone(root_bone)
	var lower: int = skeleton.find_bone(middle_bone)
	var tip_bone: int = skeleton.find_bone(end_bone)
	if upper < 0 or lower < 0 or tip_bone < 0:
		return
	var goal: Vector3 = skeleton.global_transform.affine_inverse() * target.global_position
	var root: Vector3 = skeleton.get_bone_global_pose(upper).origin
	var mid: Vector3 = skeleton.get_bone_global_pose(lower).origin
	var tip: Vector3 = skeleton.get_bone_global_pose(tip_bone).origin
	var pole: Vector3 = mid + pole_direction.normalized() * root.distance_to(mid)
	var solved: Dictionary = TwoBoneIK.solve(root, mid, tip, goal, pole)
	var new_mid: Vector3 = solved["mid"]
	var new_tip: Vector3 = solved["tip"]
	_aim_bone(skeleton, upper, mid - root, new_mid - root)
	var mid_now: Vector3 = skeleton.get_bone_global_pose(lower).origin
	var tip_now: Vector3 = skeleton.get_bone_global_pose(tip_bone).origin
	_aim_bone(skeleton, lower, tip_now - mid_now, new_tip - mid_now)


# Rotates a bone so a direction along from_dir points along to_dir (as
# GiantLegIKModifier does).
func _aim_bone(skeleton: Skeleton3D, bone: int, from_dir: Vector3, to_dir: Vector3) -> void:
	if from_dir.length_squared() < 0.0000001 or to_dir.length_squared() < 0.0000001:
		return
	var turn: Quaternion = Quaternion(from_dir.normalized(), to_dir.normalized())
	var new_global: Basis = Basis(turn) * skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	var parent: int = skeleton.get_bone_parent(bone)
	var parent_basis: Basis = Basis.IDENTITY
	if parent >= 0:
		parent_basis = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * new_global).get_rotation_quaternion())
