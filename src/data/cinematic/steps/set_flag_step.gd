class_name SetFlagStep
extends SequenceStep
# Sets a story flag (S5.5). `persistent` stores it in the profile (kept across
# runs); otherwise it lives in the run. The sequencer remembers it for
# BranchSteps of the same sequence; the stage writes it to the world state.

@export var flag: StringName = &""
@export var value: bool = true
@export var persistent: bool = false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, flag != &"", "flag is empty")
	return errors
