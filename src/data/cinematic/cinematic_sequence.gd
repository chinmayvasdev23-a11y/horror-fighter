class_name CinematicSequence
extends Resource
# An ordered list of steps run by the Sequencer. Used by cutscenes, comic
# pages, first-person scenes and special moves alike (D-19).

@export var sequence_id: StringName = &""
@export var steps: Array[SequenceStep] = []
@export var skippable: bool = true
@export var nominal_duration: float = 0.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, sequence_id != &"", "sequence_id is empty")
	var labels: Dictionary = {}
	for i: int in steps.size():
		var step: SequenceStep = steps[i]
		if step == null:
			errors.append("step %d is empty" % i)
			continue
		if step.label != &"":
			DataValidation.check(errors, not labels.has(step.label), "duplicate step label %s" % step.label)
			labels[step.label] = true
		DataValidation.merge(errors, "step %d" % i, step.validate())
	return errors
