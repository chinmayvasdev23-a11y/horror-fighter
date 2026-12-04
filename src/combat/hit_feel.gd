class_name HitFeel
extends RefCounted
# Hit-stop, stun, reaction tier and knockback numbers (D-16, B2).

enum Reaction { NONE, LIGHT, HEAVY, CRITICAL }

const STUN_CHAIN_WINDOW: float = 0.5
const STUN_DECAY: float = 0.7
const PLAYER_HIT_MIN: float = 0.083
const PLAYER_HIT_MAX: float = 0.117


static func hitstop_for(freeze: FreezeConfig, hits_already: int, region_mult: float = 1.0) -> float:
	var t: float = freeze.hitstop * pow(freeze.multihit_decay, maxi(hits_already, 0)) * region_mult
	if t <= 0.0:
		return 0.0
	return maxf(t, freeze.min_hitstop)


static func victim_hitstop(base: float, victim_is_player: bool) -> float:
	if victim_is_player:
		return clampf(base, PLAYER_HIT_MIN, PLAYER_HIT_MAX)
	return base


static func reaction_for(payload: HitPayload, armored: bool) -> Reaction:
	if armored:
		return Reaction.NONE
	match payload.tier:
		HitPayload.Tier.CRITICAL:
			return Reaction.CRITICAL
		HitPayload.Tier.HEAVY:
			return Reaction.HEAVY
	return Reaction.LIGHT


static func hitstun_for(base: float, reaction: Reaction, chain_count: int) -> float:
	# Each consecutive hit within STUN_CHAIN_WINDOW shortens hard stun by 30%,
	# except criticals (B2), which keeps infinites out of reach.
	if reaction == Reaction.NONE:
		return 0.0
	if reaction == Reaction.CRITICAL:
		return base
	return base * pow(STUN_DECAY, maxi(chain_count, 0))


static func knockback_for(payload: HitPayload, mass: CombatantStats.MassClass, direction: Vector3) -> Vector3:
	var flat: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.000001:
		return Vector3.ZERO
	return flat.normalized() * payload.knockback * CombatantStats.knockback_factor(mass)


static func trauma_for(reaction: Reaction) -> float:
	match reaction:
		Reaction.LIGHT:
			return 0.15
		Reaction.HEAVY:
			return 0.35
		Reaction.CRITICAL:
			return 0.6
	return 0.05


static func rumble_for(reaction: Reaction) -> Vector2:
	# (weak motor, strong motor) for Input.start_joy_vibration.
	match reaction:
		Reaction.LIGHT:
			return Vector2(0.35, 0.0)
		Reaction.HEAVY:
			return Vector2(0.4, 0.6)
		Reaction.CRITICAL:
			return Vector2(0.6, 1.0)
	return Vector2(0.2, 0.0)
