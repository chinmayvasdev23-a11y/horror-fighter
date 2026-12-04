class_name BossMoveEntry
extends Resource
# One move in a phase's pool, scored by the utility scorer (D-17, A3).
# The move is preferred inside [min_distance, max_distance] and when the
# player is within max_angle_deg of the boss's forward direction.

@export var action: ActionDefinition
@export var min_distance: float = 0.0
@export var max_distance: float = 3.0
@export_range(0.0, 180.0, 1.0) var max_angle_deg: float = 60.0
@export var weight: float = 1.0
@export var cooldown: float = 0.0
@export var max_consecutive: int = 2
@export var min_tier: int = 0
@export var tags: PackedStringArray = PackedStringArray()
@export var branches: Array[BranchRule] = []


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, action != null, "action is missing")
	if action != null:
		DataValidation.merge(errors, String(action.action_id), action.validate())
		for b: BranchRule in branches:
			if b != null:
				DataValidation.check(errors, b.marker_index < action.branch_markers.size(), "branch uses marker %d but the action has %d markers" % [b.marker_index, action.branch_markers.size()])
	DataValidation.check(errors, max_distance >= min_distance, "max_distance is below min_distance")
	DataValidation.check(errors, weight > 0.0, "weight must be above 0")
	DataValidation.check(errors, max_consecutive >= 1, "max_consecutive must be at least 1")
	DataValidation.check(errors, min_tier >= 0 and min_tier <= 3, "min_tier must be 0-3")
	for i: int in branches.size():
		if branches[i] == null:
			errors.append("branch %d is empty" % i)
		else:
			DataValidation.merge(errors, "branch %d" % i, branches[i].validate())
	return errors
