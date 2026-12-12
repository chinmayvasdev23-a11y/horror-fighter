class_name WaitForInputStep
extends SequenceStep
# Holds the sequence until the player presses `action` (S5.5). With a positive
# `timeout` it moves on by itself after that many seconds. A skip also ends
# it. The presenter that shows the "press to continue" hint reads the open
# action from the stage.

@export var action: StringName = &"interact"
@export var timeout: float = 0.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, action != &"", "action is empty")
	DataValidation.check(errors, timeout >= 0.0, "timeout must not be negative")
	return errors
