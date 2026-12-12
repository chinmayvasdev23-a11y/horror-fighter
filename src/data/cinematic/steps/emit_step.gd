class_name EmitStep
extends SequenceStep
# Posts a game event (S5.5) that achievements and telemetry can count: the
# story stage sends it on EventBus.game_event.

@export var event_name: StringName = &""
@export var data: Dictionary = {}


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, event_name != &"", "event_name is empty")
	return errors
