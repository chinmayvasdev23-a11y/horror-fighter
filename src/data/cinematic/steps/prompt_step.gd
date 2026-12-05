class_name PromptStep
extends SequenceStep
# A timed button prompt (S3.6): brace prompts when the player is hit by a
# special, the resonance prompt when the player lands one (D-09). Shows the
# prompt for `window` seconds or until the action is pressed, then stores
# whether it was pressed as the result `result_id` (empty = the step's
# label), which DamageStep and JumpStep read. Presses before the prompt opens
# do not count. Not skippable by default: a skip waits for it.

@export var action: StringName = &""
@export var window: float = 0.5
@export var caption_key: String = ""
@export var result_id: StringName = &""


func _init() -> void:
	skippable = false


func result_name() -> StringName:
	return result_id if result_id != &"" else label


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, action != &"", "action is empty")
	DataValidation.check(errors, window > 0.0, "window must be positive")
	DataValidation.check(errors, result_name() != &"", "needs a result_id or a label")
	return errors
