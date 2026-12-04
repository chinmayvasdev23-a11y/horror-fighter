class_name SurfaceLimbIKModifier
extends SkeletonModifier3D
# Two-bone limb IK onto whatever surface the body stands on (S2.10): floor,
# wall or ceiling. Like GiantLegIKModifier, but "down" is the skeleton's own
# -Y, so a crawler on the ceiling plants its hands and feet on the ceiling.
# Each limb is (root, mid, tip) bone names; the tip is ray-cast along -up
# from ray_height above it and moved onto the hit, keeping its animated
# height above the body's surface plane (SurfaceCrawler.limb_target).
# pole_forward bends the middle joint toward the body's front (-Z, knees)
# when true and toward its back (+Z, elbows of a crawler) when false.
# Without a tree, physics world or hit, a limb stays as animated.

@export var roots: PackedStringArray = PackedStringArray()
@export var mids: PackedStringArray = PackedStringArray()
@export var tips: PackedStringArray = PackedStringArray()
@export var pole_forward: Array[bool] = []
@export var ray_height: float = 0.8
@export var ray_length: float = 2.0
@export_flags_3d_physics var collision_mask: int = 1
var excluded_bodies: Array[RID] = []


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null or not skeleton.is_inside_tree():
		return
	var world: World3D = skeleton.get_world_3d()
	if world == null or world.direct_space_state == null:
		return
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	var to_world: Transform3D = skeleton.global_transform
	var world_to_skel: Transform3D = to_world.affine_inverse()
	var up: Vector3 = to_world.basis.y.normalized()
	var limbs: int = mini(roots.size(), mini(mids.size(), tips.size()))
	for i: int in limbs:
		var root: int = skeleton.find_bone(roots[i])
		var mid: int = skeleton.find_bone(mids[i])
		var tip: int = skeleton.find_bone(tips[i])
		if root < 0 or mid < 0 or tip < 0:
			continue
		var tip_world: Vector3 = to_world * skeleton.get_bone_global_pose(tip).origin
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(tip_world + up * ray_height, tip_world - up * ray_length, collision_mask)
		query.exclude = excluded_bodies
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			continue
		var hit_pos: Vector3 = hit["position"]
		var target: Vector3 = world_to_skel * SurfaceCrawler.limb_target(tip_world, to_world.origin, up, hit_pos)
		var forward_pole: bool = pole_forward[i] if i < pole_forward.size() else true
		_solve(skeleton, root, mid, tip, target, forward_pole)


func _solve(skeleton: Skeleton3D, root: int, mid: int, tip: int, target: Vector3, forward_pole: bool) -> void:
	var a: Vector3 = skeleton.get_bone_global_pose(root).origin
	var b: Vector3 = skeleton.get_bone_global_pose(mid).origin
	var c: Vector3 = skeleton.get_bone_global_pose(tip).origin
	var pole_dir: Vector3 = Vector3(0.0, 0.0, -1.0 if forward_pole else 1.0)
	var solved: Dictionary = TwoBoneIK.solve(a, b, c, target, b + pole_dir * a.distance_to(b))
	var new_mid: Vector3 = solved["mid"]
	var new_tip: Vector3 = solved["tip"]
	_aim(skeleton, root, b - a, new_mid - a)
	var mid_origin: Vector3 = skeleton.get_bone_global_pose(mid).origin
	var tip_origin: Vector3 = skeleton.get_bone_global_pose(tip).origin
	_aim(skeleton, mid, tip_origin - mid_origin, new_tip - mid_origin)


func _aim(skeleton: Skeleton3D, bone: int, from_dir: Vector3, to_dir: Vector3) -> void:
	if from_dir.length_squared() < 0.0000001 or to_dir.length_squared() < 0.0000001:
		return
	var delta: Quaternion = Quaternion(from_dir.normalized(), to_dir.normalized())
	var new_global: Basis = Basis(delta) * skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	var parent: int = skeleton.get_bone_parent(bone)
	var parent_basis: Basis = Basis.IDENTITY
	if parent >= 0:
		parent_basis = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * new_global).get_rotation_quaternion())
