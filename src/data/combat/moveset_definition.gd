class_name MovesetDefinition
extends Resource
# The player's moves and movement numbers. Empty dodge, deflect and guard
# slots are built from DefenseConfig, so their timings live in one place.

@export var light_chain: Array[ActionDefinition] = []
@export var heavy: ActionDefinition
@export var special: SpecialDefinition
@export var heal: ActionDefinition
@export var jump: ActionDefinition
@export var dodge: ActionDefinition
@export var deflect: ActionDefinition
@export var guard: ActionDefinition
# Used while gripping a climb zone (S3.13b): a stab into the body (its
# weak-point hurt capsules carry the bonus).
@export var climb_stab: ActionDefinition

@export_group("Movement")
@export var walk_speed: float = 2.0
@export var run_speed: float = 4.5
@export var sprint_speed: float = 6.5
@export var sprint_stamina_per_second: float = 12.0
@export var turn_speed_deg: float = 720.0
@export var combo_grace: float = 0.3


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, not light_chain.is_empty(), "light_chain is empty")
	for i: int in light_chain.size():
		if light_chain[i] == null:
			errors.append("light %d is empty" % i)
		else:
			DataValidation.merge(errors, "light %d" % i, light_chain[i].validate())
			DataValidation.check(errors, light_chain[i].has_tag("light"), "light %d lacks the light tag" % i)
	for pair: Array in [["heavy", heavy], ["heal", heal], ["jump", jump], ["dodge", dodge], ["deflect", deflect], ["guard", guard], ["climb_stab", climb_stab]]:
		var action: ActionDefinition = pair[1]
		if action != null:
			DataValidation.merge(errors, str(pair[0]), action.validate())
	if special != null:
		DataValidation.merge(errors, "special", special.validate())
	DataValidation.check(errors, run_speed > 0.0 and sprint_speed >= run_speed, "sprint_speed must be at least run_speed")
	return errors
