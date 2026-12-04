class_name ScalingConfig
extends Resource
# Scaling by the boss's position in the run (D-10, revised). N is the number
# of bosses already beaten, so the 17th boss is as hard in a 17-boss run as in
# a 29-boss run. Boss multipliers are 1 + slope * N; the hidden power gives
# the player a matching rise. The moveset tier is the number of thresholds
# that N has reached. Values are provisional until research A9.

@export var boss_hp_per_boss: float = 0.06
@export var boss_damage_per_boss: float = 0.035
@export var boss_posture_per_boss: float = 0.03
@export var player_damage_per_boss: float = 0.045
@export var player_hp_per_boss: float = 0.03
@export var tier_thresholds: PackedInt32Array = PackedInt32Array([4, 9, 17])
@export var max_index: int = 28


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, boss_hp_per_boss >= 0.0, "boss_hp_per_boss is negative")
	DataValidation.check(errors, boss_damage_per_boss >= 0.0, "boss_damage_per_boss is negative")
	DataValidation.check(errors, boss_posture_per_boss >= 0.0, "boss_posture_per_boss is negative")
	DataValidation.check(errors, player_damage_per_boss >= 0.0, "player_damage_per_boss is negative")
	DataValidation.check(errors, player_hp_per_boss >= 0.0, "player_hp_per_boss is negative")
	for i: int in range(1, tier_thresholds.size()):
		DataValidation.check(errors, tier_thresholds[i] > tier_thresholds[i - 1], "tier_thresholds must be strictly ascending")
	DataValidation.check(errors, max_index >= 0, "max_index is negative")
	return errors
