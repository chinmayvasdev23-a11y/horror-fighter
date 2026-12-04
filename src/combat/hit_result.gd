class_name HitResult
extends RefCounted
# What one contact did (technical design §4.6). Built and applied by
# DamageResolver, then broadcast on EventBus.hit_resolved for presentation.

enum Outcome { IGNORED, EVADED, PERFECT_EVADE, DEFLECTED, GUARDED, GUARD_BROKEN, ARMORED, HIT, POSTURE_BROKEN, KILLED }

var outcome: Outcome = Outcome.IGNORED
var attacker_id: StringName = &""
var defender_id: StringName = &""
var action_id: StringName = &""
var region_id: StringName = &""
var category: int = 0
var tier: int = 0
var hp_damage: float = 0.0
var chip_damage: float = 0.0
var defender_posture_damage: float = 0.0
var attacker_posture_damage: float = 0.0
var stamina_damage: float = 0.0
var attacker_meter_gain: float = 0.0
var defender_meter_gain: float = 0.0
var regain_won: float = 0.0
var hitstop_attacker: float = 0.0
var hitstop_defender: float = 0.0
var hitstun: float = 0.0
var reaction: int = 0
var knockback: Vector3 = Vector3.ZERO
var point: Vector3 = Vector3.ZERO
var direction: Vector3 = Vector3.FORWARD
var attacker_posture_broken: bool = false
var defender_posture_broken: bool = false
var killed: bool = false
var slow_attacker_scale: float = 1.0
var slow_attacker_time: float = 0.0
# Breakable parts (S2.6): the part the contact hit, damage to its pool, and
# whether this hit broke it.
var part_id: StringName = &""
var part_damage: float = 0.0
var part_broken: bool = false
# Set by arena devices (S3.15): a mounted weapon or a device effect dealt this.
var from_device: bool = false
# The arm group whose action landed, empty for the body (S2.3).
var arm_group: StringName = &""


# XL bosses react only to these hits (S2.7).
func is_data_marked() -> bool:
	return part_broken or from_device


func landed() -> bool:
	return outcome == Outcome.HIT or outcome == Outcome.POSTURE_BROKEN or outcome == Outcome.KILLED or outcome == Outcome.ARMORED


func blocked() -> bool:
	return outcome == Outcome.GUARDED or outcome == Outcome.GUARD_BROKEN or outcome == Outcome.DEFLECTED


func evaded() -> bool:
	return outcome == Outcome.EVADED or outcome == Outcome.PERFECT_EVADE


func outcome_name() -> String:
	return Outcome.keys()[outcome]


func describe() -> String:
	return "%s -> %s [%s] %s hp=%.1f posture=%.1f/%.1f" % [attacker_id, defender_id, action_id, outcome_name(), hp_damage, defender_posture_damage, attacker_posture_damage]


func to_event() -> Dictionary:
	return {
		"attacker": attacker_id,
		"defender": defender_id,
		"action": action_id,
		"outcome": outcome_name(),
		"region": region_id,
		"category": category,
		"hp_damage": hp_damage,
		"killed": killed,
		"part": part_id,
		"part_broken": part_broken,
		"from_device": from_device,
	}
