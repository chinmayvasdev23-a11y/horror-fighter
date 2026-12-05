class_name LabelStep
extends SequenceStep
# A jump target and nothing else (S3.6). Any step's `label` can be jumped to;
# this one exists so a sequence can mark a place without a step there.


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, label != &"", "label is empty")
	return errors
