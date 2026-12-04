extends TestCase

# Columns: N, boss hp, boss damage, boss posture, tier, player damage, player hp.
# Player columns are -1.0 where the table does not list them.
const TABLE := [
	[0, 1.00, 1.00, 1.00, 0, 1.00, 1.00],
	[4, 1.24, 1.14, 1.12, 1, 1.18, 1.12],
	[8, 1.48, 1.28, 1.24, 1, 1.36, 1.24],
	[12, 1.72, 1.42, 1.36, 2, -1.0, -1.0],
	[16, 1.96, 1.56, 1.48, 2, -1.0, -1.0],
	[22, 2.32, 1.77, 1.66, 3, -1.0, -1.0],
	[28, 2.68, 1.98, 1.84, 3, 2.26, 1.84],
]


func test_table() -> void:
	var cfg: ScalingConfig = ScalingConfig.new()
	for row: Array in TABLE:
		var n: int = row[0]
		var m: Dictionary = RunScaling.boss_multipliers(cfg, n)
		assert_almost(float(m["hp"]), float(row[1]), 0.0001, "hp at N=%d" % n)
		assert_almost(float(m["damage"]), float(row[2]), 0.0001, "damage at N=%d" % n)
		assert_almost(float(m["posture"]), float(row[3]), 0.0001, "posture at N=%d" % n)
		assert_eq(int(m["tier"]), int(row[4]), "tier at N=%d" % n)
		var pm: Dictionary = RunScaling.player_multipliers(cfg, n)
		var pd: float = row[5]
		var ph: float = row[6]
		if pd >= 0.0:
			assert_almost(float(pm["damage"]), pd, 0.0001, "player damage at N=%d" % n)
			assert_almost(float(pm["hp"]), ph, 0.0001, "player hp at N=%d" % n)


func test_tiers() -> void:
	var cfg: ScalingConfig = ScalingConfig.new()
	assert_eq(RunScaling.tier_for_index(cfg, 0), 0)
	assert_eq(RunScaling.tier_for_index(cfg, 3), 0)
	assert_eq(RunScaling.tier_for_index(cfg, 4), 1)
	assert_eq(RunScaling.tier_for_index(cfg, 8), 1)
	assert_eq(RunScaling.tier_for_index(cfg, 9), 2)
	assert_eq(RunScaling.tier_for_index(cfg, 16), 2)
	assert_eq(RunScaling.tier_for_index(cfg, 17), 3)
	assert_eq(RunScaling.tier_for_index(cfg, 28), 3)


func test_index_clamps_to_max() -> void:
	var cfg: ScalingConfig = ScalingConfig.new()
	var far: Dictionary = RunScaling.boss_multipliers(cfg, 40)
	var last: Dictionary = RunScaling.boss_multipliers(cfg, 28)
	assert_almost(float(far["hp"]), float(last["hp"]))
	assert_almost(float(far["damage"]), float(last["damage"]))
	assert_almost(float(far["posture"]), float(last["posture"]))
	assert_eq(int(far["tier"]), 3)
	var below: Dictionary = RunScaling.boss_multipliers(cfg, -3)
	assert_almost(float(below["hp"]), 1.0)
	var pfar: Dictionary = RunScaling.player_multipliers(cfg, 40)
	assert_almost(float(pfar["damage"]), 2.26)


func test_apply_to_boss_and_fixed_tier() -> void:
	var stats: CombatantStats = CombatantStats.new()
	stats.max_hp = 1000.0
	var boss: BossDefinition = BossDefinition.new()
	var c: Combatant = Combatant.new(&"boss", stats, 1)
	var tier: int = RunScaling.apply_to_boss(c, boss, ScalingConfig.new(), 12)
	assert_almost(c.health.max_hp, 1720.0)
	assert_almost(c.health.hp, 1720.0)
	assert_eq(tier, 2)
	boss.override_fixed_tier = 0
	var fixed: Combatant = Combatant.new(&"boss2", stats, 1)
	assert_eq(RunScaling.apply_to_boss(fixed, boss, ScalingConfig.new(), 28), 0)
