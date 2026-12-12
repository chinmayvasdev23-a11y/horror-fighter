class_name BranchStep
extends SequenceStep
# Jumps to `target` when a condition holds, otherwise to `else_target` (empty =
# carry on with the next step) (S5.5). The condition is either a flag
# (`flag` equals `expected`; the sequence's own SetFlag steps count, then the
# stage's flags) or an earlier choice of this sequence (`choice_id` was
# answered with `option_id`). Set exactly one of the two. A target of `end`
# ends the sequence. A branch always waits for completion.

@export var flag: StringName = &""
@export var expected: bool = true
@export var choice_id: StringName = &""
@export var option_id: StringName = &""
@export var target: StringName = &""
@export var else_target: StringName = &""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	var by_flag: bool = flag != &""
	var by_choice: bool = choice_id != &"" or option_id != &""
	DataValidation.check(errors, by_flag != by_choice, "set either flag or choice_id with option_id")
	DataValidation.check(errors, not by_choice or (choice_id != &"" and option_id != &""), "choice_id and option_id go together")
	DataValidation.check(errors, target != &"", "target is empty")
	DataValidation.check(errors, wait_for_completion, "a branch must wait for completion")
	return errors
