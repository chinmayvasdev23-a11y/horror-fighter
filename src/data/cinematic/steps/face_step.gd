class_name FaceStep
extends SequenceStep
# Turns `actor` to face `toward` (an actor name the stage resolves) over
# `duration` seconds (S5.5). The step waits for the turn unless
# wait_for_completion is off. A skip lets the actor end facing it.

@export var actor: StringName = &""
@export var toward: StringName = &""
@export var duration: float = 0.3


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, actor != &"", "actor is empty")
	DataValidation.check(errors, toward != &"", "toward is empty")
	DataValidation.check(errors, duration >= 0.0, "duration must not be negative")
	return errors
