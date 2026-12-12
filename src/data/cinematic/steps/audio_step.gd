class_name AudioStep
extends SequenceStep
# Plays one audio cue through the audio director (S5.5). Never waits; the cue
# plays on its own.

@export var cue_id: StringName = &""
@export var bus: StringName = &"sfx"


func _init() -> void:
	wait_for_completion = false


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, cue_id != &"", "cue_id is empty")
	DataValidation.check(errors, bus != &"", "bus is empty")
	return errors
