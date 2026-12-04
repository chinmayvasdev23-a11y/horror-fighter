class_name AngularLimitModifier
extends SkeletonModifier3D
# Limits how fast each bone's pose rotation may change per second so giants
# feel heavy (build plan S2.9, TD 8.8). Place it LAST among the skeleton's
# modifiers. It remembers the rotations it output last frame and moves toward
# the animated rotation by at most max_degrees_per_second * delta.
# Only the bones in `bones` are limited (empty = none). Limit procedural bones
# (IK legs, serpent segments), never the bones an attack clip swings: slowing
# those would make the visible blow land after its active window, which hides
# the real timing from the player (D-14, D-17).

@export var max_degrees_per_second: float = 240.0
# Bone name -> max degrees per second override.
@export var bone_limits: Dictionary = {}
@export var bones: PackedStringArray = PackedStringArray()

var _last: Array[Quaternion] = []
var _seen: Array[bool] = []
var _limits: PackedFloat32Array = PackedFloat32Array()
var _bone_count: int = -1


# Rotates from toward to by at most max_angle radians (shortest path).
static func limit_step(from: Quaternion, to: Quaternion, max_angle: float) -> Quaternion:
	var d: float = clampf(absf(from.dot(to)), 0.0, 1.0)
	var angle: float = 2.0 * acos(d)
	if angle <= max_angle or angle < 0.000001:
		return to
	if max_angle <= 0.0:
		return from
	return from.slerp(to, max_angle / angle).normalized()


func reset() -> void:
	_bone_count = -1


func _process_modification_with_delta(delta: float) -> void:
	var skeleton: Skeleton3D = get_skeleton()
	if skeleton == null:
		return
	var count: int = skeleton.get_bone_count()
	if count != _bone_count:
		_configure(skeleton, count)
	for i: int in count:
		if _limits[i] < 0.0:
			continue
		var target: Quaternion = skeleton.get_bone_pose_rotation(i)
		var out: Quaternion = target
		if _seen[i]:
			var max_angle: float = deg_to_rad(_limits[i]) * maxf(delta, 0.0)
			out = limit_step(_last[i], target, max_angle)
			skeleton.set_bone_pose_rotation(i, out)
		_last[i] = out
		_seen[i] = true


func _configure(skeleton: Skeleton3D, count: int) -> void:
	_bone_count = count
	_last.clear()
	_seen.clear()
	_limits.resize(count)
	for i: int in count:
		_last.append(skeleton.get_bone_pose_rotation(i))
		_seen.append(false)
		var bone_name: String = skeleton.get_bone_name(i)
		# -1 marks a bone left alone.
		var limit: float = max_degrees_per_second if bones.has(bone_name) else -1.0
		if bone_limits.has(bone_name):
			var override: float = bone_limits[bone_name]
			limit = override
		_limits[i] = limit
