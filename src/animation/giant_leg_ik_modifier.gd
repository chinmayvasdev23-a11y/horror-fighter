class_name GiantLegIKModifier
extends SkeletonModifier3D
# Two-bone leg IK on floor ray-casts for giant rigs (build plan S2.9, TD 8.8).
# Place it after DeadBlendModifier. For each leg it casts a ray down from
# ray_height above the animated foot, moves the foot to the floor while
# keeping its animated height above the skeleton origin plane, solves the leg
# with TwoBoneIK and writes thigh and shin rotations. The pelvis is lowered by
# the largest downward foot correction so the legs can still reach.
# Everything is computed in skeleton space; legs are index-matched across the
# three bone name arrays. Without a tree, physics world or hit, a leg is left
# as animated.

@export var thigh_bones: PackedStringArray = PackedStringArray()
@export var shin_bones: PackedStringArray = PackedStringArray()
@export var foot_bones: PackedStringArray = PackedStringArray()
@export var pelvis_bone: String = "pelvis"
@export var ray_height: float = 1.5
@export var ray_length: float = 4.0
@export_flags_3d_physics var collision_mask: int = 1
@export var max_step_adjust: float = 0.6
# Bodies the rays ignore (the giant's own body).
var excluded_bodies: Array[RID] = []


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or not skeleton.is_inside_tree():
		return
	var world: World3D = skeleton.get_world_3d()
	if world == null:
		return
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	if space == null:
		return
	var legs: int = mini(thigh_bones.size(), mini(shin_bones.size(), foot_bones.size()))
	if legs == 0:
		return
	var to_world: Transform3D = skeleton.global_transform
	var world_to_skel: Transform3D = to_world.affine_inverse()
	var thighs: Array[int] = []
	var shins: Array[int] = []
	var feet: Array[int] = []
	var corrections: Array[float] = []
	var targets: Array[Vector3] = []
	var lowest: float = 0.0
	for leg: int in legs:
		var thigh: int = skeleton.find_bone(thigh_bones[leg])
		var shin: int = skeleton.find_bone(shin_bones[leg])
		var foot: int = skeleton.find_bone(foot_bones[leg])
		if thigh < 0 or shin < 0 or foot < 0:
			continue
		var foot_world: Vector3 = to_world * skeleton.get_bone_global_pose(foot).origin
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			foot_world + Vector3.UP * ray_height,
			foot_world + Vector3.DOWN * ray_length,
			collision_mask)
		query.exclude = excluded_bodies
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			continue
		var hit_pos: Vector3 = hit["position"]
		var animated_height: float = foot_world.y - to_world.origin.y
		var wanted_y: float = hit_pos.y + maxf(animated_height, 0.0)
		var correction: float = clampf(wanted_y - foot_world.y, -max_step_adjust, max_step_adjust)
		thighs.append(thigh)
		shins.append(shin)
		feet.append(foot)
		corrections.append(correction)
		targets.append(world_to_skel * (foot_world + Vector3.UP * correction))
		lowest = minf(lowest, correction)
	if thighs.is_empty():
		return
	# Lower the pelvis by the lowest foot correction, then re-aim the legs.
	var pelvis: int = skeleton.find_bone(pelvis_bone)
	var pelvis_shift: Vector3 = Vector3.ZERO
	if pelvis >= 0 and lowest < 0.0:
		pelvis_shift = world_to_skel.basis * Vector3(0.0, lowest, 0.0)
		skeleton.set_bone_pose_position(pelvis, skeleton.get_bone_pose_position(pelvis) + pelvis_shift)
	for i: int in thighs.size():
		# The leg moved with the pelvis, so the foot target is already in place.
		_solve_leg(skeleton, thighs[i], shins[i], feet[i], targets[i])


func _solve_leg(skeleton: Skeleton3D, thigh: int, shin: int, foot: int, target: Vector3) -> void:
	var root: Vector3 = skeleton.get_bone_global_pose(thigh).origin
	var mid: Vector3 = skeleton.get_bone_global_pose(shin).origin
	var tip: Vector3 = skeleton.get_bone_global_pose(foot).origin
	# Knees bend toward -Z (the character faces -Z).
	var pole: Vector3 = mid + Vector3(0.0, 0.0, -1.0) * root.distance_to(mid)
	var solved: Dictionary = TwoBoneIK.solve(root, mid, tip, target, pole)
	var new_mid: Vector3 = solved["mid"]
	var new_tip: Vector3 = solved["tip"]
	_aim_bone(skeleton, thigh, mid - root, new_mid - root)
	var shin_origin: Vector3 = skeleton.get_bone_global_pose(shin).origin
	var foot_origin: Vector3 = skeleton.get_bone_global_pose(foot).origin
	_aim_bone(skeleton, shin, foot_origin - shin_origin, new_tip - shin_origin)


# Rotates a bone so a direction that currently points along from_dir points
# along to_dir, by editing its local pose rotation.
func _aim_bone(skeleton: Skeleton3D, bone: int, from_dir: Vector3, to_dir: Vector3) -> void:
	if from_dir.length_squared() < 0.0000001 or to_dir.length_squared() < 0.0000001:
		return
	var a: Vector3 = from_dir.normalized()
	var b: Vector3 = to_dir.normalized()
	var delta: Quaternion = Quaternion(a, b)
	var bone_basis: Basis = skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	var new_global: Basis = Basis(delta) * bone_basis
	var parent: int = skeleton.get_bone_parent(bone)
	var parent_basis: Basis = Basis.IDENTITY
	if parent >= 0:
		parent_basis = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	var local: Basis = parent_basis.inverse() * new_global
	skeleton.set_bone_pose_rotation(bone, local.get_rotation_quaternion())
