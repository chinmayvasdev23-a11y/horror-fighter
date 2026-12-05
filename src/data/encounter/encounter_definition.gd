class_name EncounterDefinition
extends Resource
# One fight (D-32, S3.8): the boss actors, how it ends, the arena, and how
# many actors may attack at once (attack_tokens).
# end_condition:
#   MAIN_DOWN        the only actor (or every MAIN actor) is down; single-actor
#                    encounters only, so a group fight must choose explicitly,
#   ALL_DOWN         every actor that counts is down (captives never count),
#   ACTOR_DOWN       end_actor_key is down (a summoner, whatever its summons do),
#   DEVICE_STATE     end_device_id reaches end_device_state,
#   SURVIVE_SECONDS  the player lasts end_seconds.
# triggers change a phase or enrage actors when another actor goes down (S3.8).

enum EndCondition { MAIN_DOWN, ALL_DOWN, ACTOR_DOWN, DEVICE_STATE, SURVIVE_SECONDS }

@export var encounter_id: StringName = &""
@export var actors: Array[EncounterActorDef] = []
@export var end_condition: EndCondition = EndCondition.MAIN_DOWN
@export var end_actor_key: StringName = &""
@export var end_device_id: StringName = &""
@export var end_device_state: StringName = &""
@export var end_seconds: float = 0.0
@export var attack_tokens: int = 1
@export var arena: ArenaDefinition
@export var triggers: Array[EncounterTrigger] = []


func actor(key: StringName) -> EncounterActorDef:
	for a: EncounterActorDef in actors:
		if a != null and a.actor_key == key:
			return a
	return null


func boss_ids() -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	for a: EncounterActorDef in actors:
		if a != null and not out.has(String(a.boss_id)):
			out.append(String(a.boss_id))
	return out


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, encounter_id != &"", "encounter_id is empty")
	DataValidation.check(errors, not actors.is_empty(), "no actors")
	DataValidation.check(errors, attack_tokens >= 1, "attack_tokens must be at least 1")
	var keys: PackedStringArray = PackedStringArray()
	var mains: int = 0
	for i: int in actors.size():
		var a: EncounterActorDef = actors[i]
		if a == null:
			errors.append("actor %d is empty" % i)
			continue
		DataValidation.merge(errors, "actor %d" % i, a.validate())
		DataValidation.check(errors, not keys.has(String(a.actor_key)), "actor_key %s is used twice" % a.actor_key)
		keys.append(String(a.actor_key))
		if a.role == EncounterActorDef.Role.MAIN:
			mains += 1
	DataValidation.check(errors, mains >= 1, "no actor has the MAIN role")
	match end_condition:
		EndCondition.MAIN_DOWN:
			DataValidation.check(errors, actors.size() <= 1, "an encounter with more than one actor needs an explicit end condition")
		EndCondition.ACTOR_DOWN:
			DataValidation.check(errors, keys.has(String(end_actor_key)), "end_actor_key %s is not an actor here" % end_actor_key)
		EndCondition.DEVICE_STATE:
			DataValidation.check(errors, arena != null, "DEVICE_STATE needs an arena with devices")
			if arena != null:
				var device: ArenaDeviceDef = arena.device(end_device_id)
				DataValidation.check(errors, device != null, "end_device_id %s is not a device in the arena" % end_device_id)
				if device != null:
					DataValidation.check(errors, device.states.has(String(end_device_state)), "device %s has no state %s" % [end_device_id, end_device_state])
		EndCondition.SURVIVE_SECONDS:
			DataValidation.check(errors, end_seconds > 0.0, "SURVIVE_SECONDS needs end_seconds above 0")
	for i: int in triggers.size():
		var t: EncounterTrigger = triggers[i]
		if t == null:
			errors.append("trigger %d is empty" % i)
			continue
		DataValidation.merge(errors, "trigger %d" % i, t.validate())
		for key: StringName in [t.down_actor_key, t.target_actor_key]:
			DataValidation.check(errors, key == &"" or keys.has(String(key)), "trigger %d names unknown actor %s" % [i, key])
	if arena != null:
		DataValidation.merge(errors, "arena", arena.validate())
	return errors
