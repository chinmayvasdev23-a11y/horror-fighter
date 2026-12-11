class_name HapticPatterns
extends RefCounted
# The pattern library (technical design §10.4): one pattern per hit tier,
# deflect, guard, the heartbeat beat, and the climbing and colossus
# footstep patterns (D-29 to D-34 additions). All numbers are provisional and
# go to the owner's hands at M4.

# A footstep is felt out to this distance (m) and not at all beyond it.
const FOOTSTEP_RANGE: float = 60.0
const FOOTSTEP_MIN_SCALE: float = 0.05
# Damage at which a hit reaches full strength; weaker hits start at HIT_SCALE_MIN.
const HIT_SCALE_MIN: float = 0.6
const HIT_FULL_DAMAGE: float = 60.0
# What the player's own attacks feel like next to being hit.
const DEALT_SCALE: float = 0.7


static func light_tap() -> HapticPattern:
	return HapticPattern.new(&"light_tap", _list([Vector4(0.0, 0.08, 0.35, 0.0)]), 1)


static func heavy_thump() -> HapticPattern:
	return HapticPattern.new(&"heavy_thump", _list([Vector4(0.0, 0.14, 0.4, 0.6), Vector4(0.14, 0.12, 0.15, 0.3)]), 2)


static func critical_double() -> HapticPattern:
	return HapticPattern.new(&"critical_double", _list([Vector4(0.0, 0.1, 0.6, 1.0), Vector4(0.17, 0.14, 0.6, 1.0)]), 3)


static func deflect_click() -> HapticPattern:
	return HapticPattern.new(&"deflect_click", _list([Vector4(0.0, 0.03, 0.8, 0.0)]), 3)


static func guard_crackle() -> HapticPattern:
	var list: Array[Vector4] = []
	for i: int in 4:
		list.append(Vector4(float(i) * 0.05, 0.025, 0.5, 0.0))
	return HapticPattern.new(&"guard_crackle", list, 1)


# One lub-dub of the low-HP heartbeat; the strong motor carries it.
static func heartbeat_beat() -> HapticPattern:
	return HapticPattern.new(&"heartbeat", _list([Vector4(0.0, 0.09, 0.0, 0.5), Vector4(0.16, 0.08, 0.0, 0.35)]), 0)


# A colossus footstep felt `distance` metres away, or null when too far.
# `size_scale` is the walker's weight (1.0 for a giant).
static func footstep(distance: float, size_scale: float = 1.0) -> HapticPattern:
	var s: float = footstep_scale(distance, size_scale)
	if s < FOOTSTEP_MIN_SCALE:
		return null
	var list: Array[Vector4] = [Vector4(0.0, 0.16, 0.1 * s, 0.9 * s), Vector4(0.16, 0.2, 0.05 * s, 0.4 * s)]
	return HapticPattern.new(&"footstep", list, 1)


static func footstep_scale(distance: float, size_scale: float = 1.0) -> float:
	var near: float = clampf(1.0 - maxf(distance, 0.0) / FOOTSTEP_RANGE, 0.0, 1.0)
	return clampf(near * near * size_scale, 0.0, 1.0)


# Strength 0-1 of the whole pattern for a hit of this much damage.
static func hit_scale(hp_damage: float) -> float:
	return lerpf(HIT_SCALE_MIN, 1.0, clampf(hp_damage / HIT_FULL_DAMAGE, 0.0, 1.0))


# Pattern for a contact, or null when the player did not feel it (no hit, or
# an evade). Returns the strength through `out_scale[0]`.
static func for_hit(r: HitResult, player_id: StringName, out_scale: Array[float]) -> HapticPattern:
	var taken: bool = r.defender_id == player_id
	if not taken and r.attacker_id != player_id:
		return null
	var strength: float = 1.0 if taken else DEALT_SCALE
	var pattern: HapticPattern = null
	match r.outcome:
		HitResult.Outcome.DEFLECTED:
			pattern = deflect_click()
		HitResult.Outcome.GUARDED:
			pattern = guard_crackle()
		HitResult.Outcome.GUARD_BROKEN:
			pattern = heavy_thump()
		HitResult.Outcome.HIT, HitResult.Outcome.POSTURE_BROKEN, HitResult.Outcome.KILLED, HitResult.Outcome.ARMORED:
			match r.reaction as HitFeel.Reaction:
				HitFeel.Reaction.CRITICAL:
					pattern = critical_double()
				HitFeel.Reaction.HEAVY:
					pattern = heavy_thump()
				_:
					pattern = light_tap()
			if r.outcome == HitResult.Outcome.KILLED:
				pattern = critical_double()
			strength *= hit_scale(r.hp_damage)
	if pattern != null:
		out_scale.clear()
		out_scale.append(strength)
	return pattern


static func _list(pulse_list: Array[Vector4]) -> Array[Vector4]:
	return pulse_list
