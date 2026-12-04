class_name MountedWeaponDef
extends Resource
# A weapon the player mounts and aims (D-31): ballista, cannon, or something
# invented. Shots hit lock points and parts; part_damage goes to the part's
# pool, hp_damage to the boss.

@export var ammo: int = 3
@export var reload_time: float = 4.0
@export var hp_damage: float = 80.0
@export var part_damage: float = 120.0
@export var projectile_speed: float = 60.0
@export var max_yaw_deg: float = 60.0
@export var max_pitch_deg: float = 45.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, ammo >= 1, "ammo must be at least 1")
	DataValidation.check(errors, reload_time >= 0.0, "reload_time cannot be negative")
	DataValidation.check(errors, projectile_speed > 0.0, "projectile_speed must be above 0")
	return errors
