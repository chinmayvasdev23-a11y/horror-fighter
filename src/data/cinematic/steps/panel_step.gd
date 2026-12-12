class_name PanelStep
extends SequenceStep
# Shows one comic panel (S5.5; the presenter is S5.6). `page_id` and
# `panel_id` name what the stage shows, `transition` is the reveal (fade,
# slide, page_turn, bleed: the presenter reads it). The step waits until the
# player presses `advance_action`, or for `hold` seconds when that is
# positive; hold 0 waits for the press only. The panel stays up until the
# next panel or the end of the sequence.

@export var page_id: StringName = &""
@export var panel_id: StringName = &""
@export var transition: StringName = &"fade"
@export var hold: float = 0.0
@export var advance_action: StringName = &"interact"


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, page_id != &"", "page_id is empty")
	DataValidation.check(errors, panel_id != &"", "panel_id is empty")
	DataValidation.check(errors, hold >= 0.0, "hold must not be negative")
	DataValidation.check(errors, advance_action != &"", "advance_action is empty")
	return errors
