class_name JumpStep
extends SequenceStep
# Continues at the step labelled `target` (S3.6). With `if_result` set, it
# jumps only when that result (a prompt's, or `lethal`) equals `expected`;
# otherwise it falls through. A target of `end` ends the sequence.

const END: StringName = &"end"

@export var target: StringName = &""
@export var if_result: StringName = &""
@export var expected: bool = true


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, target != &"", "target is empty")
	return errors
