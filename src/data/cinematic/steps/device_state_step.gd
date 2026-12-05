class_name DeviceStateStep
extends SequenceStep
# Sets an arena device's state (S3.6 v2, D-31): the sword comes out of the
# stone, a gate opens.

@export var device_id: StringName = &""
@export var state: StringName = &""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, device_id != &"", "device_id is empty")
	DataValidation.check(errors, state != &"", "state is empty")
	return errors
