class_name DamageResolver
extends RefCounted
# Applies one contact to two combatants (technical design §4.6) and returns
# what happened. Checks, in order: invulnerability (perfect evade inside the
# perfect sub-window), deflect, guard, armour, then a clean hit.
#
# Meter is gained once per action instance (staleness per attack command,
# D-08), on the action's first contact.
#
# attacker_ex is the executor running the action: the body's, or an arm
# group's on many-armed bosses (S2.3). Null means the body's.
# A clean hit on a capsule with a part_id also damages that part's pool
# (S2.6); main HP takes the part's main_damage_share until it breaks.
# A mounted weapon's shot is not an action: resolve_shot() (S3.15d).

const SHOT_ACTION_ID: StringName = &"mounted_shot"


static func resolve(attacker: Combatant, defender: Combatant, action: ActionDefinition, contact: HitContact, ctx: HitContext = null, attacker_ex: ActionExecutor = null) -> HitResult:
	if ctx == null:
		ctx = HitContext.new()
	var aex: ActionExecutor = attacker_ex if attacker_ex != null else attacker.executor
	var r: HitResult = HitResult.new()
	r.attacker_id = attacker.actor_id
	r.defender_id = defender.actor_id
	r.action_id = action.action_id
	r.category = action.category
	r.point = contact.point if contact != null else Vector3.ZERO
	r.direction = contact.direction if contact != null else Vector3.FORWARD
	var payload: HitPayload = action.payload if action.payload != null else HitPayload.new()
	r.tier = payload.tier
	var freeze: FreezeConfig = action.freeze_or_default()
	var region: HurtCapsuleDef = contact.region if contact != null else null
	if region != null:
		r.region_id = region.region_id
	var region_damage: float = region.damage_mult if region != null else 1.0
	var region_posture: float = region.posture_mult if region != null else 1.0
	var region_hitstop: float = region.hitstop_mult if region != null else 1.0
	var first_contact: bool = aex.hits_landed == 0

	if defender.is_dead() or defender.cinematic_invulnerable:
		r.outcome = HitResult.Outcome.IGNORED
		return r

	var evasion: int = _evasion(defender, payload)
	if evasion > 0:
		if evasion == 2:
			var dc: DefenseConfig = defender.defense.config
			r.outcome = HitResult.Outcome.PERFECT_EVADE
			defender.meter.add_flat(dc.perfect_dodge_meter)
			r.defender_meter_gain = dc.perfect_dodge_meter
			r.slow_attacker_scale = dc.perfect_dodge_slow_scale
			r.slow_attacker_time = dc.perfect_dodge_slow_time
			attacker.clock.slow(dc.perfect_dodge_slow_scale, dc.perfect_dodge_slow_time)
			defender.buffer.flush()
		else:
			r.outcome = HitResult.Outcome.EVADED
		return r

	var covered: bool = ctx.attack_in_front() and not ctx.unblockable and not payload.is_grab

	if defender.is_deflecting() and payload.deflectable and covered:
		var dcfg: DefenseConfig = defender.defense.config
		r.outcome = HitResult.Outcome.DEFLECTED
		r.attacker_posture_damage = payload.posture_damage * dcfg.deflect_attacker_posture_mult * defender.posture_damage_scale
		r.attacker_posture_broken = attacker.posture.add(r.attacker_posture_damage)
		r.defender_posture_damage = payload.posture_damage * dcfg.deflect_defender_posture_mult * attacker.posture_damage_scale
		defender.posture.add(r.defender_posture_damage, true)
		r.defender_meter_gain = defender.meter.on_just_parry()
		defender.defense.on_deflect_success()
		defender.executor.confirm_hit()
		aex.notify_contact(true)
		r.hitstop_attacker = freeze.blockstop
		r.hitstop_defender = freeze.blockstop
		attacker.clock.freeze(freeze.blockstop)
		defender.clock.freeze(freeze.blockstop)
		return r

	if defender.is_guarding() and payload.guardable and covered:
		var gcfg: DefenseConfig = defender.defense.config
		var raw_hp: float = _hp_damage(attacker, defender, payload, region_damage, ctx)
		r.chip_damage = defender.health.damage(raw_hp * payload.chip_ratio, true)
		r.stamina_damage = payload.guard_stamina_cost
		defender.stamina.drain(r.stamina_damage)
		r.defender_posture_damage = payload.posture_damage * region_posture * gcfg.guard_posture_mult * attacker.posture_damage_scale
		var posture_broke: bool = defender.posture.add(r.defender_posture_damage)
		r.defender_posture_broken = posture_broke
		if first_contact:
			r.attacker_meter_gain = attacker.meter.on_action_landed(action.category, true)
		aex.notify_contact(true)
		r.hitstop_attacker = freeze.blockstop
		r.hitstop_defender = freeze.blockstop
		attacker.clock.freeze(freeze.blockstop)
		defender.clock.freeze(freeze.blockstop)
		if defender.health.is_dead():
			r.outcome = HitResult.Outcome.KILLED
			r.killed = true
		elif defender.stamina.is_empty() or posture_broke:
			r.outcome = HitResult.Outcome.GUARD_BROKEN
			if not posture_broke:
				defender.begin_stun(gcfg.guard_break_stun)
		else:
			r.outcome = HitResult.Outcome.GUARDED
		return r

	var hp: float = _hp_damage(attacker, defender, payload, region_damage, ctx)
	var armored: bool = false
	var armor: ArmorWindow = defender.executor.state.armor
	if armor == null:
		armor = defender.track_armor
	if armor != null:
		hp *= 1.0 - armor.damage_reduction
		armored = payload.poise_damage <= armor.poise_bonus
	var hits_before: int = aex.hits_landed
	if region != null and region.part_id != &"" and defender.parts.has_part(region.part_id):
		var pid: StringName = region.part_id
		r.part_id = pid
		var share: float = defender.parts.main_share(pid)
		if not defender.parts.is_broken(pid):
			var before: float = defender.parts.hp(pid)
			r.part_broken = defender.parts.damage(pid, hp)
			r.part_damage = before - defender.parts.hp(pid)
		hp *= share
	r.hp_damage = defender.health.damage(hp, false)
	r.defender_posture_damage = payload.posture_damage * region_posture * attacker.posture_damage_scale
	r.defender_posture_broken = defender.posture.add(r.defender_posture_damage)
	if first_contact:
		r.attacker_meter_gain = attacker.meter.on_action_landed(action.category, false)
	r.defender_meter_gain = defender.meter.on_hurt(false)
	r.regain_won = attacker.health.on_dealt_damage(r.hp_damage)
	aex.notify_contact(false)
	var reaction: HitFeel.Reaction = HitFeel.reaction_for(payload, armored)
	r.reaction = reaction
	var stop: float = HitFeel.hitstop_for(freeze, hits_before, region_hitstop)
	r.hitstop_attacker = stop
	r.hitstop_defender = HitFeel.victim_hitstop(stop, defender.is_player)
	attacker.clock.freeze(r.hitstop_attacker)
	defender.clock.freeze(r.hitstop_defender)
	r.knockback = HitFeel.knockback_for(payload, defender.stats.mass_class, r.direction)
	if defender.health.is_dead():
		r.outcome = HitResult.Outcome.KILLED
		r.killed = true
		return r
	if r.defender_posture_broken:
		r.outcome = HitResult.Outcome.POSTURE_BROKEN
		return r
	if reaction != HitFeel.Reaction.NONE:
		var chain: int = defender.stun_chain_count(defender.local_time())
		r.hitstun = HitFeel.hitstun_for(freeze.hitstun, reaction, chain)
		defender.begin_stun(r.hitstun)
	r.outcome = HitResult.Outcome.ARMORED if armored else HitResult.Outcome.HIT
	return r


# A mounted weapon's shot on one capsule (S3.15d). The weapon gives the two
# numbers: part_damage to the capsule's part (when it has an unbroken one) and
# hp_damage to the boss, whole (the part's main_damage_share is for attacks).
# Both take the region's multiplier and the shooter's and victim's scales.
# Armour and projectile or full invulnerability count; a shot cannot be guarded
# or deflected, and gives no meter, posture, hit-stop, stun or knockback, so it
# never stops a colossus's motion track. from_device marks it for XL bosses.
static func resolve_shot(attacker: Combatant, defender: Combatant, weapon: MountedWeaponDef, region: HurtCapsuleDef, point: Vector3, direction: Vector3) -> HitResult:
	var r: HitResult = HitResult.new()
	r.attacker_id = attacker.actor_id
	r.defender_id = defender.actor_id
	r.action_id = SHOT_ACTION_ID
	r.point = point
	r.direction = direction
	r.tier = HitPayload.Tier.HEAVY
	r.from_device = true
	if region != null:
		r.region_id = region.region_id
	if defender.is_dead() or defender.cinematic_invulnerable:
		r.outcome = HitResult.Outcome.IGNORED
		return r
	var payload: HitPayload = HitPayload.new()
	payload.is_projectile = true
	if _evasion(defender, payload) > 0:
		r.outcome = HitResult.Outcome.EVADED
		return r
	var mult: float = attacker.damage_scale * defender.damage_taken_scale
	if region != null:
		mult *= region.damage_mult
	var armored: bool = false
	var armor: ArmorWindow = defender.executor.state.armor
	if armor == null:
		armor = defender.track_armor
	if armor != null:
		mult *= 1.0 - armor.damage_reduction
		armored = true
	if region != null and region.part_id != &"" and defender.parts.has_part(region.part_id):
		r.part_id = region.part_id
		if not defender.parts.is_broken(r.part_id):
			var before: float = defender.parts.hp(r.part_id)
			r.part_broken = defender.parts.damage(r.part_id, weapon.part_damage * mult)
			r.part_damage = before - defender.parts.hp(r.part_id)
	r.hp_damage = defender.health.damage(weapon.hp_damage * mult, false)
	# LIGHT is the additive flinch: a clip would hide a swing that goes on (D-17).
	r.reaction = HitFeel.Reaction.NONE if armored else HitFeel.Reaction.LIGHT
	if defender.health.is_dead():
		r.outcome = HitResult.Outcome.KILLED
		r.killed = true
	else:
		r.outcome = HitResult.Outcome.ARMORED if armored else HitResult.Outcome.HIT
	return r


static func _hp_damage(attacker: Combatant, defender: Combatant, payload: HitPayload, region_mult: float, ctx: HitContext) -> float:
	if ctx.fixed_hp_damage >= 0.0:
		return ctx.fixed_hp_damage
	return payload.hp_damage * region_mult * attacker.damage_scale * defender.damage_taken_scale * ctx.mitigation


static func _evasion(defender: Combatant, payload: HitPayload) -> int:
	# 0 = no evasion, 1 = evaded, 2 = perfect evade.
	var result: int = 0
	var t: float = defender.executor.time
	for w: InvulnWindow in defender.executor.state.open_invulns:
		var applies: bool = false
		match w.kind:
			InvulnWindow.Kind.FULL:
				applies = true
			InvulnWindow.Kind.LOWER_BODY:
				applies = payload.height == HitPayload.Height.LOW
			InvulnWindow.Kind.GRAB:
				applies = payload.is_grab
			InvulnWindow.Kind.PROJECTILE:
				applies = payload.is_projectile
		if applies:
			if w.is_perfect_at(t):
				return 2
			result = 1
	return result
