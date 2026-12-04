class_name BranchRule
extends Resource
# OnIf branch (D-17): at the running move's branch marker number
# marker_index, if the condition holds, chain into next_action with the given
# probability. min_value and max_value bound DISTANCE_BAND (metres) and
# ANGLE_OVER (degrees).

enum Condition {
	ALWAYS,
	DISTANCE_BAND,
	ANGLE_OVER,
	PLAYER_DODGED_LEFT,
	PLAYER_DODGED_RIGHT,
	PLAYER_DODGED_BACK,
	PLAYER_HEALING,
	PLAYER_GUARDING,
	PLAYER_AIRBORNE,
	PLAYER_BEHIND,
}

@export var marker_index: int = 0
@export var condition: Condition = Condition.ALWAYS
@export var min_value: float = 0.0
@export var max_value: float = 999.0
@export var next_action: ActionDefinition
@export_range(0.0, 1.0, 0.01) var probability: float = 1.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, next_action != null, "next_action is missing")
	DataValidation.check(errors, marker_index >= 0, "marker_index cannot be negative")
	if condition == Condition.DISTANCE_BAND or condition == Condition.ANGLE_OVER:
		DataValidation.check(errors, max_value >= min_value, "max_value is below min_value")
	return errors
