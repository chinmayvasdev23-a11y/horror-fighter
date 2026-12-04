class_name SnapModifier
extends UncannyModifier
# Every so often a bone snaps to a wrong angle in one frame and eases back
# (D-14). Intervals and angles come from a seeded generator, so a fight
# replays the same way for the same seed.

@export var min_interval: float = 2.0
@export var max_interval: float = 6.0
@export var max_angle_deg: float = 25.0
@export var ease_time: float = 0.35
@export var seed_value: int = 1

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _until_next: float = 0.0
var _since_snap: float = 999.0
var _target_bone: int = -1
var _axis: Vector3 = Vector3.UP
var _angle: float = 0.0


static func envelope(since_snap: float, ease_length: float) -> float:
	# 1 at the snap frame, eased to 0 over ease_length.
	if since_snap < 0.0 or since_snap >= ease_length:
		return 0.0
	var t: float = since_snap / maxf(ease_length, 0.0001)
	return 1.0 - smoothstep(0.0, 1.0, t)


func _on_bound(_skeleton: Skeleton3D) -> void:
	_rng.seed = seed_value
	_until_next = _rng.randf_range(min_interval, max_interval)


func _tick(dt: float) -> void:
	_since_snap += dt
	_until_next -= dt
	if _until_next <= 0.0 and not _indices.is_empty():
		_target_bone = _indices[_rng.randi_range(0, _indices.size() - 1)]
		_axis = Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0))
		if _axis.length_squared() < 0.0001:
			_axis = Vector3.UP
		_axis = _axis.normalized()
		_angle = deg_to_rad(_rng.randf_range(0.5, 1.0) * max_angle_deg)
		_since_snap = 0.0
		_until_next = _rng.randf_range(min_interval, max_interval)


func _apply(skeleton: Skeleton3D, bone: int, weight: float, _dt: float) -> void:
	if bone != _target_bone or weight <= 0.0:
		return
	var e: float = envelope(_since_snap, ease_time) * weight
	if e > 0.0:
		UncannyModifier.rotate_pose(skeleton, bone, Quaternion(_axis, _angle * e))
