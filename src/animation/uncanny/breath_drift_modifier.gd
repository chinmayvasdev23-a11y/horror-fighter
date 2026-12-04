class_name BreathDriftModifier
extends UncannyModifier
# Slow sinusoidal sway with co-prime periods, so the rhythm never quite
# repeats (D-14). Mostly pitch on the chest, with a little roll and yaw.

@export var amplitude_deg: Vector3 = Vector3(3.0, 1.5, 1.0)
@export var periods: Vector3 = Vector3(3.7, 5.3, 7.1)

var _time: float = 0.0


static func angles(time: float, amplitude_deg: Vector3, periods: Vector3, phase: float) -> Vector3:
	var out: Vector3 = Vector3.ZERO
	for axis: int in 3:
		var period: float = maxf(periods[axis], 0.01)
		out[axis] = amplitude_deg[axis] * sin(TAU * time / period + phase * float(axis + 1))
	return out


func _tick(dt: float) -> void:
	_time += dt


func _apply(skeleton: Skeleton3D, bone: int, weight: float, _dt: float) -> void:
	if weight <= 0.0:
		return
	var deg: Vector3 = angles(_time, amplitude_deg, periods, float(bone) * 0.37) * weight
	UncannyModifier.rotate_pose(skeleton, bone, Quaternion.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z))))
