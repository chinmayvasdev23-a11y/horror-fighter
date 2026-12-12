class_name TravelStep
extends SequenceStep
# Walks the first-person camera to a mark on its path (S5.7). The step waits
# for the arrival; a skip puts the camera at the mark at once. `speed` 0 uses
# the scene's own speed.

@export var mark: StringName = &""
@export var speed: float = 0.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, mark != &"", "mark is empty")
	DataValidation.in_range(errors, speed, 0.0, RailSceneDef.MAX_SPEED, "speed")
	return errors
