class_name CombatantStats
extends Resource
# Base numbers for a fighter. Run scaling multiplies hp, damage and posture
# at encounter start (D-10).

enum MassClass { SMALL, HUMAN, LARGE, GIANT }

@export var max_hp: float = 100.0
@export var max_stamina: float = 100.0
@export var stamina_regen_delay: float = 0.6
@export var stamina_regen_rate: float = 45.0
@export var guard_stamina_regen_mult: float = 0.4
@export var damage_scale: float = 1.0
@export var damage_taken_scale: float = 1.0
@export var mass_class: MassClass = MassClass.HUMAN
@export var heal_charges: int = 3
@export var heal_amount: float = 35.0
@export var posture: PostureConfig
@export var meter: MeterConfig
@export var defense: DefenseConfig


static func knockback_factor(mass: MassClass) -> float:
	match mass:
		MassClass.SMALL:
			return 1.0
		MassClass.HUMAN:
			return 0.6
		MassClass.LARGE:
			return 0.25
		MassClass.GIANT:
			return 0.08
	return 0.6


func posture_or_default() -> PostureConfig:
	return posture if posture != null else PostureConfig.new()


func meter_or_default() -> MeterConfig:
	return meter if meter != null else MeterConfig.new()


func defense_or_default() -> DefenseConfig:
	return defense if defense != null else DefenseConfig.new()


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, max_hp > 0.0, "max_hp must be above 0")
	DataValidation.check(errors, max_stamina >= 0.0, "max_stamina cannot be negative")
	DataValidation.check(errors, heal_charges >= 0, "heal_charges cannot be negative")
	if posture != null:
		DataValidation.merge(errors, "posture", posture.validate())
	if meter != null:
		DataValidation.merge(errors, "meter", meter.validate())
	if defense != null:
		DataValidation.merge(errors, "defense", defense.validate())
	return errors
