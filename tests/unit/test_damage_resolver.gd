extends TestCase

var attacker: Combatant
var defender: Combatant
var attack: ActionDefinition


func before_each() -> void:
	attacker = Combatant.new(&"boss", CombatantStats.new(), 1)
	defender = Combatant.new(&"player", CombatantStats.new(), 0)
	attack = ActionDefinition.new()
	attack.action_id = &"slash"
	attack.category = ActionDefinition.Category.LIGHT
	attack.total_duration = 1.0
	var w: ActiveWindow = ActiveWindow.new()
	w.start = 0.0
	w.end = 0.5
	attack.active_windows.append(w)
	attack.sweeps.append(SweptVolume.new())
	attack.payload = HitPayload.new()
	attacker.start_action(attack)


func contact(region: HurtCapsuleDef = null) -> HitContact:
	var c: HitContact = HitContact.new()
	c.attacker_id = attacker.actor_id
	c.target_id = defender.actor_id
	c.region = region
	c.direction = Vector3(0, 0, 1)
	return c


func front_context() -> HitContext:
	var ctx: HitContext = HitContext.new()
	ctx.attacker_position = Vector3(0, 0, -2)
	ctx.defender_position = Vector3.ZERO
	ctx.defender_forward = Vector3.FORWARD
	return ctx


func test_clean_hit() -> void:
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	assert_eq(r.outcome, HitResult.Outcome.HIT)
	assert_almost(defender.health.hp, 90.0)
	assert_almost(defender.posture.value, 10.0)
	assert_almost(r.attacker_meter_gain, 5.0)
	assert_almost(r.defender_meter_gain, 3.0)
	assert_almost(r.hitstop_attacker, 0.05)
	assert_true(attacker.clock.is_frozen())
	assert_true(defender.clock.is_frozen())
	assert_almost(defender.stun_remaining, 0.35)
	assert_eq(attacker.executor.hits_landed, 1)


func test_second_hit_of_same_action() -> void:
	DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	assert_almost(r.attacker_meter_gain, 0.0, 0.0001, "meter once per action")
	assert_almost(r.hitstop_attacker, 0.03, 0.0001, "multi-hit decay")
	assert_almost(r.hitstun, 0.35 * 0.7, 0.0001, "stun decay within 500 ms")


func test_region_multiplier() -> void:
	var head: HurtCapsuleDef = HurtCapsuleDef.new()
	head.region_id = &"head"
	head.damage_mult = 2.0
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(head), front_context())
	assert_almost(r.hp_damage, 20.0)
	assert_eq(r.region_id, &"head")


func test_player_victim_hitstop_clamp() -> void:
	defender.is_player = true
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	assert_almost(r.hitstop_defender, 0.083)
	assert_almost(r.hitstop_attacker, 0.05)


func test_deflect() -> void:
	defender.start_action(DefenseState.build_deflect_action(defender.defense.config))
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	assert_eq(r.outcome, HitResult.Outcome.DEFLECTED)
	assert_almost(defender.health.hp, 100.0)
	assert_almost(attacker.posture.value, 15.0)
	assert_almost(defender.posture.value, 2.5)
	assert_almost(r.defender_meter_gain, 14.0)
	assert_almost(r.hitstop_defender, 0.067)
	assert_true(defender.executor.can_cancel_into(PackedStringArray(["light"])), "deflect opens a counter")


func test_attack_from_behind_ignores_deflect() -> void:
	defender.start_action(DefenseState.build_deflect_action(defender.defense.config))
	var ctx: HitContext = front_context()
	ctx.attacker_position = Vector3(0, 0, 2)
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), ctx)
	assert_eq(r.outcome, HitResult.Outcome.HIT)


func test_guard_with_chip_and_regain() -> void:
	defender.start_action(DefenseState.build_guard_action())
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	assert_eq(r.outcome, HitResult.Outcome.GUARDED)
	assert_almost(defender.health.hp, 98.0)
	assert_almost(defender.health.regain, 2.0)
	assert_almost(defender.stamina.value, 85.0)
	assert_almost(defender.posture.value, 5.0)
	assert_almost(r.attacker_meter_gain, 1.75)


func test_guard_break_on_empty_stamina() -> void:
	defender.start_action(DefenseState.build_guard_action())
	defender.stamina.drain(90.0)
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	assert_eq(r.outcome, HitResult.Outcome.GUARD_BROKEN)
	assert_true(defender.is_stunned())
	assert_false(defender.executor.is_running(), "guard is knocked out")


func test_perfect_and_late_dodge() -> void:
	defender.start_action(DefenseState.build_dodge_action(defender.defense.config))
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	assert_eq(r.outcome, HitResult.Outcome.PERFECT_EVADE)
	assert_true(attacker.clock.is_slowed())
	assert_almost(defender.meter.value, 8.0)
	defender.executor.tick(0.2)
	var late: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	assert_eq(late.outcome, HitResult.Outcome.EVADED)
	assert_almost(defender.health.hp, 100.0)


func test_low_attack_against_hop() -> void:
	var hop: ActionDefinition = ActionDefinition.new()
	hop.action_id = &"hop"
	hop.total_duration = 0.5
	var inv: InvulnWindow = InvulnWindow.new()
	inv.kind = InvulnWindow.Kind.LOWER_BODY
	inv.start = 0.0
	inv.end = 0.4
	hop.invuln_windows.append(inv)
	defender.start_action(hop)
	attack.payload.height = HitPayload.Height.LOW
	assert_eq(DamageResolver.resolve(attacker, defender, attack, contact(), front_context()).outcome, HitResult.Outcome.EVADED)
	attack.payload.height = HitPayload.Height.MID
	assert_eq(DamageResolver.resolve(attacker, defender, attack, contact(), front_context()).outcome, HitResult.Outcome.HIT)


func test_armor_absorbs_stun() -> void:
	var swing: ActionDefinition = ActionDefinition.new()
	swing.action_id = &"armored_swing"
	swing.total_duration = 1.0
	var armor: ArmorWindow = ArmorWindow.new()
	armor.start = 0.0
	armor.end = 0.8
	armor.poise_bonus = 50.0
	armor.damage_reduction = 0.25
	swing.armor_windows.append(armor)
	defender.start_action(swing)
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	assert_eq(r.outcome, HitResult.Outcome.ARMORED)
	assert_almost(r.hp_damage, 7.5)
	assert_almost(defender.stun_remaining, 0.0)
	assert_true(defender.executor.is_running(), "armoured action continues")


func test_kill() -> void:
	defender.health.damage(95.0)
	var deaths: Array = []
	defender.died.connect(func() -> void: deaths.append(true))
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	assert_eq(r.outcome, HitResult.Outcome.KILLED)
	assert_true(r.killed)
	assert_eq(deaths.size(), 1)
	var again: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	assert_eq(again.outcome, HitResult.Outcome.IGNORED)


func test_posture_break() -> void:
	defender.posture.add(95.0)
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), front_context())
	assert_eq(r.outcome, HitResult.Outcome.POSTURE_BROKEN)
	assert_true(defender.is_stunned())


func test_fixed_damage_for_specials() -> void:
	var ctx: HitContext = front_context()
	ctx.fixed_hp_damage = 22.0
	var r: HitResult = DamageResolver.resolve(attacker, defender, attack, contact(), ctx)
	assert_almost(r.hp_damage, 22.0)


func test_cinematic_invulnerability() -> void:
	defender.cinematic_invulnerable = true
	assert_eq(DamageResolver.resolve(attacker, defender, attack, contact(), front_context()).outcome, HitResult.Outcome.IGNORED)
