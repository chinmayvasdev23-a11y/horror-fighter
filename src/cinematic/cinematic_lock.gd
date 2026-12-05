class_name CinematicLock
extends RefCounted
# The one cinematic lock of a fight (S3.7, technical design §5): at most one
# special sequence or clash runs at a time. acquire() fails while the lock is
# held or while either fighter is already in a cinematic (a boss locked by its
# phase transition, say). The holder releases it; release() is idempotent.

const KIND_SPECIAL: StringName = &"special"
const KIND_CLASH: StringName = &"clash"

var attacker_id: StringName = &""
var victim_id: StringName = &""
# What holds the lock: KIND_SPECIAL or KIND_CLASH, empty when free.
var kind: StringName = &""


func is_held() -> bool:
	return kind != &""


func involves(fighter_id: StringName) -> bool:
	return is_held() and (fighter_id == attacker_id or fighter_id == victim_id)


func acquire(attacker: SimFighter, victim: SimFighter, lock_kind: StringName = KIND_SPECIAL) -> bool:
	if is_held() or attacker == null or victim == null:
		return false
	if attacker.combatant.in_cinematic or victim.combatant.in_cinematic:
		return false
	if attacker.combatant.is_dead() or victim.combatant.is_dead():
		return false
	attacker_id = attacker.id
	victim_id = victim.id
	kind = lock_kind
	return true


func release() -> void:
	attacker_id = &""
	victim_id = &""
	kind = &""
