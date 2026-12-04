class_name ArmGroupDef
extends Resource
# One independently animated arm of a many-armed boss (D-34, S2.3). The arm's
# bones get their own AnimationPlayer, AnimationDriver and ActionExecutor, so
# it can swing while the body and the other arms do something else.
# side is "l" or "r"; clips built for the right arm are mirrored for "l".

@export var group_id: StringName = &""
@export var side: String = "r"
# Shoulder, upper arm, forearm, hand (and optional weapon bones), parent first.
@export var bones: PackedStringArray = PackedStringArray()
@export var moves: Array[ActionDefinition] = []


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, group_id != &"", "group_id is empty")
	DataValidation.check(errors, side == "l" or side == "r", "side must be l or r")
	DataValidation.check(errors, bones.size() >= 4, "an arm group needs shoulder, upper arm, forearm and hand bones")
	for i: int in moves.size():
		if moves[i] == null:
			errors.append("move %d is empty" % i)
		else:
			DataValidation.merge(errors, String(moves[i].action_id), moves[i].validate())
	return errors
