class_name ReactionLayerModifier
extends SkeletonModifier3D
# Additive hit-reaction layer (technical design §8.6, S2.7). Place it after
# DeadBlendModifier. Light reactions are a procedural flinch handled here;
# react() returns false for heavy and critical tiers (and NONE) so the caller
# plays a stagger or fall clip instead.
# time_scale follows the owner's CombatClock (set it every frame from the
# driver). At 0 (hit-stop) the flinch is frozen; a react() made meanwhile is
# queued and starts on the first step after time_scale becomes positive.
# step() holds all the timing so tests can drive it without a skeleton.

@export var flinch_strength: float = 1.0

var time_scale: float = 1.0

var _flinch: HitFlinch = HitFlinch.new()
var _pending: bool = false
var _pending_direction: Vector3 = Vector3.ZERO


func flinch() -> HitFlinch:
	return _flinch


func react(tier: int, hit_direction_world: Vector3) -> bool:
	if tier != HitFeel.Reaction.LIGHT:
		return false
	if time_scale > 0.0:
		_flinch.start(hit_direction_world, flinch_strength)
		_pending = false
	else:
		_pending = true
		_pending_direction = hit_direction_world
	return true


func is_pending() -> bool:
	return _pending


func step(dt: float) -> void:
	if time_scale <= 0.0:
		return
	if _pending:
		_flinch.start(_pending_direction, flinch_strength)
		_pending = false
	_flinch.advance(dt * time_scale)


func _process_modification_with_delta(delta: float) -> void:
	step(delta)
	if not _flinch.is_active():
		return
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	var world_vec: Vector3 = _flinch.world_vector()
	var total: float = world_vec.length()
	if total < 0.000001:
		return
	var world_axis: Vector3 = world_vec / total
	var skel_basis: Basis = skeleton.global_transform.basis.orthonormalized()
	# Dictionary order is insertion order: parents come before children.
	for key: Variant in _flinch.weights.keys():
		var bone_name: StringName = StringName(str(key))
		var index: int = skeleton.find_bone(bone_name)
		if index < 0:
			continue
		var angle: float = total * _flinch.weight_for(bone_name)
		if angle < 0.000001:
			continue
		var parent_basis: Basis = skel_basis
		var parent: int = skeleton.get_bone_parent(index)
		if parent >= 0:
			parent_basis = skel_basis * skeleton.get_bone_global_pose(parent).basis.orthonormalized()
		var axis_parent: Vector3 = parent_basis.inverse() * world_axis
		var flinch_rot: Quaternion = Quaternion(axis_parent.normalized(), angle)
		skeleton.set_bone_pose_rotation(index, flinch_rot * skeleton.get_bone_pose_rotation(index))
