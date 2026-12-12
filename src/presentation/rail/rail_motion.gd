class_name RailMotion
extends RefCounted
# How far along its path a first-person camera is (S5.7). Each travel eases in
# and out (smoothstep), and is timed so that its fastest point, not its
# average, is the asked speed.

# smoothstep's steepest slope: its peak speed over its average speed.
const PEAK: float = 1.5

var distance: float = 0.0
var target_mark: StringName = &""

var _from: float = 0.0
var _to: float = 0.0
var _time: float = 0.0
var _duration: float = 0.0


func reset(at: float = 0.0) -> void:
	distance = at
	target_mark = &""
	_from = at
	_to = at
	_time = 0.0
	_duration = 0.0


# Starts walking from here to `to_distance`; returns the seconds it takes.
func start(mark_id: StringName, to_distance: float, speed: float) -> float:
	target_mark = mark_id
	_from = distance
	_to = to_distance
	_time = 0.0
	_duration = PEAK * absf(_to - _from) / maxf(speed, 0.01)
	return _duration


func advance(delta: float) -> void:
	if not is_moving():
		return
	_time = minf(_time + maxf(delta, 0.0), _duration)
	distance = lerpf(_from, _to, smoothstep(0.0, 1.0, _time / _duration))


# Puts the camera at the end of the travel to `mark_id`. Ignored when a later
# travel has taken over.
func arrive(mark_id: StringName) -> void:
	if mark_id != target_mark:
		return
	distance = _to
	_time = _duration


func is_moving() -> bool:
	return _time < _duration


# Seconds of the current travel still to walk.
func remaining() -> float:
	return maxf(_duration - _time, 0.0)


# How much of the current travel is done, 0 to 1 (1 when standing).
func fraction() -> float:
	return smoothstep(0.0, 1.0, _time / _duration) if is_moving() else 1.0


# The yaw of the path's direction at `at` (0 faces -Z); `fallback` where the
# path has no horizontal direction.
static func heading_at(curve: Curve3D, at: float, fallback: float = 0.0) -> float:
	var total: float = curve.get_baked_length()
	var behind: Vector3 = curve.sample_baked(clampf(at - 0.1, 0.0, total))
	var ahead: Vector3 = curve.sample_baked(clampf(at + 0.1, 0.0, total))
	var along: Vector3 = ahead - behind
	if Vector2(along.x, along.z).length_squared() < 0.000001:
		return fallback
	return atan2(-along.x, -along.z)
