class_name EncounterActorDef
extends Resource
# One boss actor in an encounter (D-32). actor_key is unique inside the
# encounter (a trio uses one boss_id three times with three keys). Actors
# with the same non-empty shared_bar group share one HUD bar (S1.2).
# Actors with spawn_at_start = false arrive later (summons, adds).

enum Role { MAIN, PARTNER, SUMMON, CAPTIVE, ADD }

@export var actor_key: StringName = &""
@export var boss_id: StringName = &""
@export var role: Role = Role.MAIN
@export var spawn_offset: Vector3 = Vector3.ZERO
@export var spawn_at_start: bool = true
@export var shared_bar: StringName = &""


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, actor_key != &"", "actor_key is empty")
	DataValidation.check(errors, boss_id != &"", "boss_id is empty")
	return errors
