class_name RailLook
extends RefCounted
# Where a first-person camera looks (S5.7): a resting heading that follows the
# path at a limited turn rate, plus the player's own yaw and pitch inside the
# scene's limits. There is no roll anywhere. Angles are radians; yaw 0 faces -Z
# and grows to the left, pitch grows upward.

# The fastest the resting view turns by itself, for comfort.
const MAX_TURN_DEG_PER_S: float = 60.0

var base_yaw: float = 0.0
var yaw: float = 0.0
var pitch: float = 0.0
var yaw_limit: float = deg_to_rad(70.0)
var pitch_up: float = deg_to_rad(40.0)
var pitch_down: float = deg_to_rad(35.0)


func set_limits(yaw_deg: float, up_deg: float, down_deg: float) -> void:
	yaw_limit = deg_to_rad(yaw_deg)
	pitch_up = deg_to_rad(up_deg)
	pitch_down = deg_to_rad(down_deg)
	add(0.0, 0.0)


# Faces `heading` at once, looking straight ahead (the start of a scene).
func snap(heading: float) -> void:
	base_yaw = heading
	yaw = 0.0
	pitch = 0.0


func turn_toward(heading: float, delta: float) -> void:
	var most: float = deg_to_rad(MAX_TURN_DEG_PER_S) * maxf(delta, 0.0)
	base_yaw += clampf(angle_difference(base_yaw, heading), -most, most)


func add(yaw_delta: float, pitch_delta: float) -> void:
	yaw = clampf(yaw + yaw_delta, -yaw_limit, yaw_limit)
	pitch = clampf(pitch + pitch_delta, -pitch_down, pitch_up)


func view_yaw() -> float:
	return base_yaw + yaw


func forward() -> Vector3:
	return Basis.from_euler(Vector3(pitch, view_yaw(), 0.0)) * Vector3.FORWARD


# The yaw and pitch offsets that look from `eye` at `point` when resting at
# `heading`, before any limit.
static func offsets_to(eye: Vector3, point: Vector3, heading: float) -> Vector2:
	var to: Vector3 = point - eye
	if to.length_squared() < 0.000001:
		return Vector2.ZERO
	var side: float = angle_difference(heading, atan2(-to.x, -to.z))
	return Vector2(side, atan2(to.y, Vector2(to.x, to.z).length()))


# True when a sphere at `point` can be looked at within the limits from `eye`,
# with the view resting at `heading`.
func reaches(eye: Vector3, point: Vector3, radius: float, heading: float) -> bool:
	var off: Vector2 = offsets_to(eye, point, heading)
	var slack: float = atan2(radius, maxf(eye.distance_to(point), 0.001))
	return absf(off.x) <= yaw_limit + slack and off.y <= pitch_up + slack and off.y >= -pitch_down - slack
