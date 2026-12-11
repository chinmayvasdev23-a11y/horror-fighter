class_name HapticPattern
extends RefCounted
# One rumble pattern: a list of pulses played on the pad's two motors
# (technical design §10.4). Plain data; HapticPlayer plays it.

# Each pulse is (start s, duration s, weak motor 0-1, strong motor 0-1).
var id: StringName = &""
var pulses: Array[Vector4] = []
# A higher priority pattern is not dropped when every voice is busy.
var priority: int = 0


func _init(pattern_id: StringName = &"", pulse_list: Array[Vector4] = [], pattern_priority: int = 0) -> void:
	id = pattern_id
	pulses = pulse_list
	priority = pattern_priority


func duration() -> float:
	var longest: float = 0.0
	for p: Vector4 in pulses:
		longest = maxf(longest, p.x + p.y)
	return longest


# Motor levels (weak, strong) at time t, the loudest pulse winning on each motor.
func sample(t: float) -> Vector2:
	var out: Vector2 = Vector2.ZERO
	for p: Vector4 in pulses:
		if t >= p.x and t < p.x + p.y:
			out.x = maxf(out.x, p.z)
			out.y = maxf(out.y, p.w)
	return out
