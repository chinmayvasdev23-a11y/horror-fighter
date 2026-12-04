class_name UncannyModifier
extends SkeletonModifier3D
# Base of the deliberately wrong motion layers (D-14, technical design §8.7).
# Place them after IK. Each subclass works on `bones` and scales its effect
# by weight_for(bone): intensity x dread_scale x guard_weight, and zero on
# weapon bones while the TelegraphGuard says the weapon must read cleanly.
# Subclasses implement _apply(skeleton, bone_index, weight, dt).

@export var bones: PackedStringArray = PackedStringArray()
@export_range(0.0, 2.0, 0.01) var intensity: float = 1.0

# Set by the Dread Director (animation channel); 1 = authored strength.
var dread_scale: float = 1.0
# Set by TelegraphGuard each frame.
var guard_weight: float = 1.0
var weapon_bones: PackedStringArray = PackedStringArray()
var exclude_weapon_bones: bool = false
# Follows the fighter's clock: 0 freezes the layer during hit-stop.
var time_scale: float = 1.0

var _indices: PackedInt32Array = PackedInt32Array()
var _bound_skeleton: Skeleton3D = null


func weight_for(bone_name: String) -> float:
	if exclude_weapon_bones and weapon_bones.has(bone_name):
		return 0.0
	return clampf(intensity * dread_scale * guard_weight, 0.0, 2.0)


func _process_modification_with_delta(delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	if skeleton != _bound_skeleton:
		_bind(skeleton)
	var dt: float = delta * maxf(time_scale, 0.0)
	_tick(dt)
	for i: int in _indices:
		var w: float = weight_for(skeleton.get_bone_name(i))
		_apply(skeleton, i, w, dt)


func _bind(skeleton: Skeleton3D) -> void:
	_bound_skeleton = skeleton
	_indices = PackedInt32Array()
	for b: String in bones:
		var idx: int = skeleton.find_bone(b)
		if idx >= 0:
			_indices.append(idx)
	_on_bound(skeleton)


func _on_bound(_skeleton: Skeleton3D) -> void:
	pass


func _tick(_dt: float) -> void:
	pass


func _apply(_skeleton: Skeleton3D, _bone: int, _weight: float, _dt: float) -> void:
	pass


static func rotate_pose(skeleton: Skeleton3D, bone: int, offset: Quaternion) -> void:
	# Applies offset on top of the bone's current pose rotation (parent space).
	skeleton.set_bone_pose_rotation(bone, (offset * skeleton.get_bone_pose_rotation(bone)).normalized())
