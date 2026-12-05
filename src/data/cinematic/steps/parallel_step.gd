class_name ParallelStep
extends SequenceStep
# Runs its steps at the same time (S3.6) and finishes when every one of them
# that waits for completion has finished. Labels and jumps are not allowed
# inside.

@export var steps: Array[SequenceStep] = []


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, not steps.is_empty(), "has no steps")
	for i: int in steps.size():
		var step: SequenceStep = steps[i]
		if step == null:
			errors.append("step %d is empty" % i)
			continue
		DataValidation.check(errors, not (step is JumpStep or step is LabelStep), "step %d: no labels or jumps inside a parallel step" % i)
		DataValidation.merge(errors, "step %d" % i, step.validate())
	return errors
