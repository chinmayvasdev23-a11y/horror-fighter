class_name CameraShakeStep
extends SequenceStep
# Shakes the camera (S5.5): `strength` is the camera rig's trauma (0 to 1),
# held for `duration` seconds. It runs beside the chain by default; turn
# wait_for_completion on to wait for it.

@export var strength: float = 0.4
@export var duration: float = 0.4


func _init() -> void:
	wait_for_completion = false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.in_range(errors, strength, 0.0, 1.0, "strength")
	DataValidation.check(errors, duration > 0.0, "duration must be positive")
	return errors
