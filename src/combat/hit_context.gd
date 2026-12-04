class_name HitContext
extends RefCounted
# Spatial and special-case information for DamageResolver. Positions and
# facing decide whether a guard or deflect covers the attack (attacks from
# behind cannot be guarded). fixed_hp_damage >= 0 replaces the computed HP
# damage (specials deal a share of max HP, D-09).

var attacker_position: Vector3 = Vector3.ZERO
var defender_position: Vector3 = Vector3.ZERO
var defender_forward: Vector3 = Vector3.FORWARD
var guard_arc_deg: float = 180.0
var mitigation: float = 1.0
var fixed_hp_damage: float = -1.0
var unblockable: bool = false


func attack_in_front() -> bool:
	var to_attacker: Vector3 = attacker_position - defender_position
	to_attacker.y = 0.0
	var fwd: Vector3 = Vector3(defender_forward.x, 0.0, defender_forward.z)
	if to_attacker.length_squared() < 0.000001 or fwd.length_squared() < 0.000001:
		return true
	var cos_limit: float = cos(deg_to_rad(guard_arc_deg * 0.5))
	return to_attacker.normalized().dot(fwd.normalized()) >= cos_limit - 0.000001
