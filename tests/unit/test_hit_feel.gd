extends TestCase


func test_hitstop_decay_and_floor() -> void:
	var f: FreezeConfig = FreezeConfig.light()
	assert_almost(HitFeel.hitstop_for(f, 0), 0.05)
	assert_almost(HitFeel.hitstop_for(f, 1), 0.03)
	assert_almost(HitFeel.hitstop_for(f, 10), 0.017, 0.0001, "never below the minimum")
	assert_almost(HitFeel.hitstop_for(FreezeConfig.heavy(), 0), 0.1)
	assert_almost(HitFeel.hitstop_for(FreezeConfig.finisher(), 0), 0.183)


func test_region_scales_hitstop() -> void:
	assert_almost(HitFeel.hitstop_for(FreezeConfig.light(), 0, 2.0), 0.1)


func test_stun_decay_spares_criticals() -> void:
	assert_almost(HitFeel.hitstun_for(0.35, HitFeel.Reaction.LIGHT, 2), 0.35 * 0.49)
	assert_almost(HitFeel.hitstun_for(0.9, HitFeel.Reaction.CRITICAL, 5), 0.9)
	assert_almost(HitFeel.hitstun_for(0.5, HitFeel.Reaction.NONE, 0), 0.0)


func test_reaction_tiers() -> void:
	var p: HitPayload = HitPayload.new()
	assert_eq(HitFeel.reaction_for(p, false), HitFeel.Reaction.LIGHT)
	p.tier = HitPayload.Tier.HEAVY
	assert_eq(HitFeel.reaction_for(p, false), HitFeel.Reaction.HEAVY)
	p.tier = HitPayload.Tier.CRITICAL
	assert_eq(HitFeel.reaction_for(p, false), HitFeel.Reaction.CRITICAL)
	assert_eq(HitFeel.reaction_for(p, true), HitFeel.Reaction.NONE)


func test_knockback_scales_with_mass() -> void:
	var p: HitPayload = HitPayload.new()
	p.knockback = 1.0
	var dir: Vector3 = Vector3(0, 0.5, -1)
	var human: Vector3 = HitFeel.knockback_for(p, CombatantStats.MassClass.HUMAN, dir)
	var giant: Vector3 = HitFeel.knockback_for(p, CombatantStats.MassClass.GIANT, dir)
	assert_vec_almost(human, Vector3(0, 0, -0.6))
	assert_vec_almost(giant, Vector3(0, 0, -0.08))


func test_feedback_scales_up_with_tier() -> void:
	assert_lt(HitFeel.trauma_for(HitFeel.Reaction.LIGHT), HitFeel.trauma_for(HitFeel.Reaction.CRITICAL))
	assert_lt(HitFeel.rumble_for(HitFeel.Reaction.LIGHT).y, HitFeel.rumble_for(HitFeel.Reaction.CRITICAL).y)
