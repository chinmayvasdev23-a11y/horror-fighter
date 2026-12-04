class_name ClimbFrame
extends RefCounted
# The reference frame the camera orbits in while the player climbs a moving
# body (S3.14, D-30). The climb zone's world rotation changes as the colossus
# moves; following it exactly would throw the view around, ignoring it would
# leave the camera behind. step() turns a smoothed rotation toward the zone's
# rotation with a half-life and a top turn rate, so slow motion is followed
# closely and hard swings are spread over several frames.
#
# The rig feeds it tilt_basis(zone up): the camera tilts with the surface the
# player rides but keeps its own heading, so the view does not spin each time
# the colossus turns. The rig keeps its yaw and pitch relative to this frame.

var half_life: float = 0.25
var max_turn_deg_per_s: float = 120.0

var _rotation: Quaternion = Quaternion.IDENTITY
var _active: bool = false


func reset(zone_basis: Basis) -> void:
	_rotation = zone_basis.orthonormalized().get_rotation_quaternion()
	_active = true


func clear() -> void:
	_active = false
	_rotation = Quaternion.IDENTITY


func is_active() -> bool:
	return _active


func rotation() -> Quaternion:
	return _rotation


func basis() -> Basis:
	return Basis(_rotation)


func step(zone_basis: Basis, delta: float) -> Basis:
	# Advances the smoothed frame toward zone_basis and returns it.
	var want: Quaternion = zone_basis.orthonormalized().get_rotation_quaternion()
	if not _active:
		reset(zone_basis)
		return basis()
	if delta <= 0.0:
		return basis()
	var blend: float = 1.0 if half_life <= 0.0 else 1.0 - exp(-log(2.0) / half_life * delta)
	var smoothed: Quaternion = _rotation.slerp(want, blend)
	var turn: float = _rotation.angle_to(smoothed)
	var limit: float = deg_to_rad(max_turn_deg_per_s) * delta
	if turn > limit and turn > 0.000001:
		smoothed = _rotation.slerp(smoothed, limit / turn)
	_rotation = smoothed.normalized()
	return basis()


static func angle_between_deg(a: Basis, b: Basis) -> float:
	return rad_to_deg(a.orthonormalized().get_rotation_quaternion().angle_to(b.orthonormalized().get_rotation_quaternion()))


static func tilt_basis(up: Vector3) -> Basis:
	# The shortest rotation taking world up to `up`. Straight down (a ceiling)
	# turns about the world X axis.
	var to: Vector3 = up.normalized() if up.length_squared() > 0.000001 else Vector3.UP
	var d: float = Vector3.UP.dot(to)
	var cross: Vector3 = Vector3.UP.cross(to)
	if cross.length_squared() < 0.0000000001:
		return Basis.IDENTITY if d > 0.0 else Basis(Vector3.RIGHT, PI)
	return Basis(cross.normalized(), atan2(cross.length(), d))
