class_name SerpentChainModifier
extends SkeletonModifier3D
# Applies SerpentChain to a serpent colossus's spine segments (S2.9). Place it
# after DeadBlendModifier. segment_bones run front to back and end with the
# tip bone (MannequinRig.SEGMENT_TIP). Each frame the first segment stays
# where the animation put it; the rest are dragged after it and each segment
# bone is turned to point at its dragged child. Joint positions persist in
# world space between frames, so the tail follows the path the body took.
# reset() forgets them (after a teleport).

@export var segment_bones: PackedStringArray = PackedStringArray()
@export var min_height: float = 0.0

var _joints: PackedVector3Array = PackedVector3Array()
var _lengths: PackedFloat32Array = PackedFloat32Array()
var _indices: PackedInt32Array = PackedInt32Array()
var _bound: Skeleton3D = null


func reset() -> void:
	_joints = PackedVector3Array()


func joints() -> PackedVector3Array:
	return _joints


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	if skeleton != _bound:
		_bind(skeleton)
	if _indices.size() < 2:
		return
	var to_world: Transform3D = skeleton.global_transform if skeleton.is_inside_tree() else skeleton.transform
	var world_to_skel: Transform3D = to_world.affine_inverse()
	var anchor: Vector3 = to_world * skeleton.get_bone_global_pose(_indices[0]).origin
	if _joints.size() != _indices.size():
		_joints = PackedVector3Array()
		for idx: int in _indices:
			_joints.append(to_world * skeleton.get_bone_global_pose(idx).origin)
	_joints = SerpentChain.drag(anchor, _joints, _lengths, min_height)
	for i: int in _indices.size() - 1:
		var bone: int = _indices[i]
		var child: int = _indices[i + 1]
		var origin: Vector3 = skeleton.get_bone_global_pose(bone).origin
		var current_dir: Vector3 = skeleton.get_bone_global_pose(child).origin - origin
		var wanted_dir: Vector3 = world_to_skel * _joints[i + 1] - origin
		_aim_bone(skeleton, bone, current_dir, wanted_dir)


func _bind(skeleton: Skeleton3D) -> void:
	_bound = skeleton
	_indices = PackedInt32Array()
	for b: String in segment_bones:
		var idx: int = skeleton.find_bone(b)
		if idx >= 0:
			_indices.append(idx)
	var rest: PackedVector3Array = PackedVector3Array()
	for idx: int in _indices:
		rest.append(skeleton.get_bone_global_rest(idx).origin)
	_lengths = SerpentChain.lengths_of(rest)
	reset()


func _aim_bone(skeleton: Skeleton3D, bone: int, from_dir: Vector3, to_dir: Vector3) -> void:
	if from_dir.length_squared() < 0.0000001 or to_dir.length_squared() < 0.0000001:
		return
	var delta: Quaternion = Quaternion(from_dir.normalized(), to_dir.normalized())
	var bone_basis: Basis = skeleton.get_bone_global_pose(bone).basis.orthonormalized()
	var new_global: Basis = Basis(delta) * bone_basis
	var parent: int = skeleton.get_bone_parent(bone)
	var parent_basis: Basis = Basis.IDENTITY
	if parent >= 0:
		parent_basis = skeleton.get_bone_global_pose(parent).basis.orthonormalized()
	skeleton.set_bone_pose_rotation(bone, (parent_basis.inverse() * new_global).get_rotation_quaternion())
