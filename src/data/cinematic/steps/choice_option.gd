class_name ChoiceOption
extends Resource
# One answer of a ChoiceStep (S5.5). `target` is the label the sequence jumps
# to when it is chosen (empty = carry on with the next step). `set_flag` is
# set on the stage when it is chosen (empty = none).

@export var option_id: StringName = &""
@export var text_key: String = ""
@export var target: StringName = &""
@export var set_flag: StringName = &""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, option_id != &"", "option_id is empty")
	DataValidation.check(errors, text_key != "", "text_key is empty")
	return errors
