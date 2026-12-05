class_name BranchRule
extends Resource
# OnIf branch (D-17): at the running move's branch marker number
# marker_index, if the condition holds, chain into next_action with the given
# probability. min_value and max_value bound DISTANCE_BAND (metres) and
# ANGLE_OVER (degrees off the boss's forward direction, 0-180). Dodge
# directions are the player's own while facing the boss (BranchContext.Dodge).
# BranchEvaluator judges the conditions. New conditions go at the end: saved
# data stores the number.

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
	DEVICE_STATE,
	PART_BROKEN,
	ACTOR_DOWN,
	PLAYER_CLIMBING,
}

@export var marker_index: int = 0
@export var condition: Condition = Condition.ALWAYS
@export var min_value: float = 0.0
@export var max_value: float = 999.0
# DEVICE_STATE: an arena device (ArenaDeviceDef) and the state it must be in.
@export var device_id: StringName = &""
@export var device_state: StringName = &""
# PART_BROKEN: one of this boss's parts (BodyPartDef.part_id).
@export var part_id: StringName = &""
# ACTOR_DOWN: an actor of the encounter (EncounterActorDef.actor_key).
@export var actor_key: StringName = &""
@export var next_action: ActionDefinition
@export_range(0.0, 1.0, 0.01) var probability: float = 1.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, next_action != null, "next_action is missing")
	DataValidation.check(errors, marker_index >= 0, "marker_index cannot be negative")
	if condition == Condition.DISTANCE_BAND or condition == Condition.ANGLE_OVER:
		DataValidation.check(errors, max_value >= min_value, "max_value is below min_value")
	if condition == Condition.DEVICE_STATE:
		DataValidation.check(errors, device_id != &"" and device_state != &"", "DEVICE_STATE needs device_id and device_state")
	if condition == Condition.PART_BROKEN:
		DataValidation.check(errors, part_id != &"", "PART_BROKEN needs part_id")
	if condition == Condition.ACTOR_DOWN:
		DataValidation.check(errors, actor_key != &"", "ACTOR_DOWN needs actor_key")
	return errors
