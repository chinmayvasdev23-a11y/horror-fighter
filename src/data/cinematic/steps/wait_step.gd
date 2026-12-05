class_name WaitStep
extends SequenceStep
# Waits a number of seconds on the sequencer's clock (S3.6).

@export var seconds: float = 0.5


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, seconds >= 0.0, "seconds is negative")
	return errors
