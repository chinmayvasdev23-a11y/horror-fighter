class_name ChoiceStep
extends SequenceStep
# Offers the player a choice (S5.5). The stage shows `prompt_key` and the
# options; the presenter answers with Sequencer.choose(index). The chosen
# option's id is stored as the sequence's answer to `choice_id` (read it with
# Sequencer.choice(choice_id) or a BranchStep), its flag is set, the stage
# records it (the story stage posts it on EventBus.choice_made), and the
# sequence jumps to its target label if it has one.
#
# `timeout` above 0 picks `default_index` after that many seconds. A skip also
# picks the default; a choice with no default cannot be skipped, so it is not
# skippable unless it has one. A choice always waits for completion.

@export var choice_id: StringName = &""
@export var prompt_key: String = ""
@export var options: Array[ChoiceOption] = []
@export var timeout: float = 0.0
@export var default_index: int = -1


func _init() -> void:
	skippable = false


func has_default() -> bool:
	return default_index >= 0 and default_index < options.size()


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, choice_id != &"", "choice_id is empty")
	DataValidation.check(errors, options.size() >= 2, "needs at least two options")
	DataValidation.check(errors, wait_for_completion, "a choice must wait for completion")
	DataValidation.check(errors, timeout >= 0.0, "timeout must not be negative")
	DataValidation.check(errors, timeout <= 0.0 or has_default(), "a timeout needs a valid default_index")
	DataValidation.check(errors, not skippable or has_default(), "a skippable choice needs a valid default_index")
	var ids: Dictionary = {}
	for i: int in options.size():
		var option: ChoiceOption = options[i]
		if option == null:
			errors.append("option %d is empty" % i)
			continue
		DataValidation.merge(errors, "option %d" % i, option.validate())
		DataValidation.check(errors, not ids.has(option.option_id), "duplicate option_id %s" % option.option_id)
		ids[option.option_id] = true
	return errors
