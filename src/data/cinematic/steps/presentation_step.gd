class_name PresentationStep
extends SequenceStep
# Switches a presentation mode (flashback, dream, hallucination, delusion;
# S5.8) on or off over `fade_time` seconds (S5.5). A mode the sequence turned
# on and did not turn off is switched off when the sequence ends or aborts, so
# a skipped scene never leaves the screen in a dream. The step does not wait
# for the fade.

@export var mode_id: StringName = &""
@export var enabled: bool = true
@export var fade_time: float = 0.5


func _init() -> void:
	wait_for_completion = false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, mode_id != &"", "mode_id is empty")
	DataValidation.check(errors, fade_time >= 0.0, "fade_time must not be negative")
	return errors
