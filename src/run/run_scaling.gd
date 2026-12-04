class_name RunScaling
extends RefCounted
# Difficulty by boss position (D-10, revised). N is the number of bosses
# already defeated this run, clamped to 0..max_index. It does not depend on the
# run length. Moveset tier = number of tier thresholds N has reached; bosses
# with override_fixed_tier >= 0 ignore it.


static func tier_for_index(cfg: ScalingConfig, boss_index: int) -> int:
	var tier: int = 0
	for t: int in cfg.tier_thresholds:
		if boss_index >= t:
			tier += 1
	return tier


static func boss_multipliers(cfg: ScalingConfig, boss_index: int) -> Dictionary:
	var n: float = float(clampi(boss_index, 0, cfg.max_index))
	return {
		"hp": 1.0 + cfg.boss_hp_per_boss * n,
		"damage": 1.0 + cfg.boss_damage_per_boss * n,
		"posture": 1.0 + cfg.boss_posture_per_boss * n,
		"tier": tier_for_index(cfg, clampi(boss_index, 0, cfg.max_index)),
	}


static func player_multipliers(cfg: ScalingConfig, rank: int) -> Dictionary:
	var n: float = float(clampi(rank, 0, cfg.max_index))
	return {
		"damage": 1.0 + cfg.player_damage_per_boss * n,
		"hp": 1.0 + cfg.player_hp_per_boss * n,
	}


static func apply_to_boss(combatant: Combatant, boss: BossDefinition, cfg: ScalingConfig, boss_index: int) -> int:
	# Scales a boss combatant and returns the moveset tier to use.
	var m: Dictionary = boss_multipliers(cfg, boss_index)
	combatant.apply_scaling(float(m["hp"]), float(m["damage"]), float(m["posture"]))
	if boss != null and boss.override_fixed_tier >= 0:
		return boss.override_fixed_tier
	return int(m["tier"])
