class_name TremorModifier
extends UncannyModifier
# Bounded high-frequency shiver on chosen bones (head, jaw, fingers; D-14).
# Deterministic: sums of incommensurate sines per bone and axis, so the
# offset never exceeds amplitude_deg x weight.

@export var amplitude_deg: float = 2.5
@export var frequency: float = 11.0

var _time: float = 0.0


static func offset(time: float, seed_value: int, amplitude_deg: float, frequency: float) -> Vector3:
	# Each component in [-1, 1] x amplitude: three sines with weights summing to 1.
	var s: float = float(seed_value) * 1.618
	var out: Vector3 = Vector3.ZERO
	for axis: int in 3:
		var p: float = s + float(axis) * 2.399
		var v: float = 0.5 * sin(TAU * frequency * time + p) + 0.3 * sin(TAU * frequency * 1.731 * time + p * 1.7) + 0.2 * sin(TAU * frequency * 2.917 * time + p * 2.3)
		out[axis] = v * amplitude_deg
	return out


func _tick(dt: float) -> void:
	_time += dt


func _apply(skeleton: Skeleton3D, bone: int, weight: float, _dt: float) -> void:
	if weight <= 0.0:
		return
	var deg: Vector3 = offset(_time, bone, amplitude_deg, frequency) * weight
	UncannyModifier.rotate_pose(skeleton, bone, Quaternion.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z))))
