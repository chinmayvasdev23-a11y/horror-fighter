class_name DeadBlendModifier
extends SkeletonModifier3D
# Dead blending on a Skeleton3D (D-11, technical design §8.3). Place it as the
# FIRST SkeletonModifier3D child of the skeleton, so it blends the raw
# animation pose before IK and the uncanny modifiers run.
# Call capture() immediately before every hard cut (AnimationPlayer.play with
# a custom blend of 0). AnimationDriver does this for you.
# time_scale follows the fighter's clock: 0 during hit-stop freezes the blend.
# This GDScript version suits rigs of up to a few dozen bones; the class can
# be replaced by a C++ node with the same interface if profiling demands it.

@export_range(0.02, 1.0, 0.01) var blend_time: float = 0.18
@export_range(0.01, 1.0, 0.005) var half_life: float = 0.08
@export var min_half_life: float = 0.04
@export var max_half_life: float = 0.20
@export var max_linear_velocity: float = 8.0
@export var max_angular_velocity: float = 25.0
# Bone name -> half-life override (heavy bones such as the pelvis steadier).
@export var bone_half_lives: Dictionary = {}

var time_scale: float = 1.0

var _blend: DeadBlend = DeadBlend.new()
var _bone_count: int = -1


func capture() -> void:
	_blend.capture()


func is_blending() -> bool:
	return _blend.active


func _process_modification_with_delta(delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	var count: int = skeleton.get_bone_count()
	if count != _bone_count:
		_configure(skeleton, count)
	_blend.blend_time = blend_time
	_blend.max_linear_velocity = max_linear_velocity
	_blend.max_angular_velocity = max_angular_velocity
	for i: int in count:
		var out: Array = _blend.evaluate(i, skeleton.get_bone_pose_position(i), skeleton.get_bone_pose_rotation(i), skeleton.get_bone_pose_scale(i))
		var pos: Vector3 = out[0]
		var rot: Quaternion = out[1]
		var scl: Vector3 = out[2]
		if _blend.active:
			skeleton.set_bone_pose_position(i, pos)
			skeleton.set_bone_pose_rotation(i, rot)
			skeleton.set_bone_pose_scale(i, scl)
		_blend.store(i, pos, rot, scl)
	_blend.end_frame(delta * maxf(time_scale, 0.0))


func _configure(skeleton: Skeleton3D, count: int) -> void:
	_bone_count = count
	_blend.resize(count, clampf(half_life, min_half_life, max_half_life))
	for key: Variant in bone_half_lives.keys():
		var index: int = skeleton.find_bone(str(key))
		if index >= 0:
			_blend.set_half_life(index, clampf(float(bone_half_lives[key]), min_half_life, max_half_life))
