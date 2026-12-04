class_name HitPayload
extends Resource
# What a hit does (technical design §4.6). Damage values are before
# multipliers (region, attacker damage scale, defender intake, run scaling).

enum Height { HIGH, MID, LOW }
enum Tier { LIGHT, HEAVY, CRITICAL }

@export var hp_damage: float = 10.0
@export var posture_damage: float = 10.0
@export var poise_damage: float = 10.0
@export var guard_stamina_cost: float = 15.0
@export_range(0.0, 1.0, 0.01) var chip_ratio: float = 0.2
@export var height: Height = Height.MID
@export var tier: Tier = Tier.LIGHT
@export var deflectable: bool = true
@export var guardable: bool = true
@export var is_grab: bool = false
@export var is_projectile: bool = false
@export var knockback: float = 0.6
@export var launches: bool = false
@export var tags: PackedStringArray = PackedStringArray()


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, hp_damage >= 0.0, "hp_damage cannot be negative")
	DataValidation.check(errors, posture_damage >= 0.0, "posture_damage cannot be negative")
	DataValidation.check(errors, not (is_grab and guardable), "grabs cannot be guardable")
	return errors
