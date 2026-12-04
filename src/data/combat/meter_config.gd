class_name MeterConfig
extends Resource
# Special meter (D-08, A4's staleness model). Each attack category keeps a
# staleness value S; freshness is max(freshness_min, freshness_ratio ^ S).

@export var cap: float = 100.0
@export var overcharge_cap: float = 130.0
@export var overcharge_decay: float = 2.0

@export_group("Base gain by category")
@export var gain_light: float = 5.0
@export var gain_heavy: float = 8.0
@export var gain_dash: float = 6.0
@export var gain_throw: float = 7.0
@export var gain_tool: float = 6.5

@export_group("Staleness")
@export var freshness_ratio: float = 0.65
@export var freshness_min: float = 0.10
@export var block_mult: float = 0.35
@export var hit_use: float = 1.0
@export var block_use: float = 0.5
@export var other_recovery: float = 0.5
@export var staleness_max: float = 4.0
@export var decay_grace: float = 2.0
@export var decay_rate: float = 0.15

@export_group("Other sources")
@export var just_parry_gain: float = 14.0
@export var just_parry_cleanse: float = 1.5
@export var hurt_gain: float = 3.0

@export_group("Boss mode")
@export var time_based: bool = false
@export var gain_per_second: float = 0.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, overcharge_cap >= cap, "overcharge_cap is below cap")
	DataValidation.check(errors, freshness_ratio > 0.0 and freshness_ratio <= 1.0, "freshness_ratio must be in (0, 1]")
	DataValidation.check(errors, freshness_min >= 0.0 and freshness_min <= 1.0, "freshness_min must be in [0, 1]")
	return errors
