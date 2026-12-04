class_name StepHoldModifier
extends UncannyModifier
# Animates the chosen bones "on twos or threes": the pose is held for
# hold_frames simulation frames, then jumps to the live animation (D-14).
# At weight w the held pose is slerped w of the way from the live pose.

@export_range(1, 6) var hold_frames: int = 2
@export var frame_time: float = 1.0 / 60.0

var _held: Dictionary = {}
var _accum: float = 0.0
var _refresh: bool = true


static func should_refresh(accum: float, hold_frames: int, frame_time: float) -> bool:
	return accum >= float(hold_frames) * frame_time - 0.000001


func _tick(dt: float) -> void:
	_accum += dt
	_refresh = should_refresh(_accum, hold_frames, frame_time) or _held.is_empty()
	if _refresh:
		_accum = 0.0


func _apply(skeleton: Skeleton3D, bone: int, weight: float, _dt: float) -> void:
	var live: Quaternion = skeleton.get_bone_pose_rotation(bone)
	if _refresh or not _held.has(bone):
		_held[bone] = live
		return
	var held: Quaternion = _held[bone]
	skeleton.set_bone_pose_rotation(bone, live.slerp(held, clampf(weight, 0.0, 1.0)))
