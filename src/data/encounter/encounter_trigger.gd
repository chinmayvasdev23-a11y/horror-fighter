class_name EncounterTrigger
extends Resource
# "When an actor goes down" (S3.8, D-32). When down_actor_key falls (empty =
# any actor), target_actor_key (empty = every other actor still standing)
# moves to phase_index and/or enrages: a summoner angered by a dead summon, a
# trio's survivors speeding up. A phase change follows the brain's rules: only
# forward, never above the run's tier, and only once the body is free.

@export var down_actor_key: StringName = &""
@export var target_actor_key: StringName = &""
# -1 = no phase change.
@export var phase_index: int = -1
@export var enrage: bool = false


# Whether the actor going down fires this trigger.
func fired_by(down_key: StringName) -> bool:
	return down_actor_key == &"" or down_actor_key == down_key


# Whether the trigger, fired by down_key, applies to actor_key.
func applies_to(actor_key: StringName, down_key: StringName) -> bool:
	if actor_key == down_key:
		return false
	return target_actor_key == &"" or target_actor_key == actor_key


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, phase_index >= -1, "phase_index must be -1 (none) or a phase")
	DataValidation.check(errors, phase_index >= 0 or enrage, "the trigger does nothing: set phase_index or enrage")
	DataValidation.check(errors, down_actor_key == &"" or down_actor_key != target_actor_key, "an actor cannot be triggered by its own fall")
	return errors
