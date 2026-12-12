class_name LineStep
extends SequenceStep
# One spoken or narrated line (S5.5). `speaker_key` and `text_key` are
# translation keys (the presenter calls tr()); `voice_cue` is an optional
# audio cue. The line waits for `advance_action`, or `hold` seconds when that
# is positive; hold 0 waits for the press only. The line is hidden once the
# step ends.

@export var speaker_key: String = ""
@export var text_key: String = ""
@export var voice_cue: StringName = &""
@export var hold: float = 0.0
@export var advance_action: StringName = &"interact"


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, text_key != "", "text_key is empty")
	DataValidation.check(errors, hold >= 0.0, "hold must not be negative")
	DataValidation.check(errors, advance_action != &"", "advance_action is empty")
	return errors
