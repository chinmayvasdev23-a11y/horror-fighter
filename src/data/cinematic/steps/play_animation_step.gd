class_name PlayAnimationStep
extends SequenceStep
# Plays a clip on an actor (S3.6). The stage returns the clip's length; with
# wait_for_completion the sequence waits length / speed.

@export var actor: StringName = &""
@export var clip: StringName = &""
@export var speed: float = 1.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, actor != &"", "actor is empty")
	DataValidation.check(errors, clip != &"", "clip is empty")
	DataValidation.check(errors, speed > 0.0, "speed must be positive")
	return errors
