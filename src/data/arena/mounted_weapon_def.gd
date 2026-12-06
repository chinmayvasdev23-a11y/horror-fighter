class_name MountedWeaponDef
extends Resource
# A weapon the player mounts and aims (D-31): ballista, cannon, or something
# invented. Shots hit lock points and parts; part_damage goes to the part's
# pool, hp_damage to the boss. A shot flies straight (MountedWeapons, S3.15d):
# no drop, projectile_radius thick, gone after max_range. The stick turns the
# weapon at aim_speed_deg, within max_yaw_deg and max_pitch_deg either side of
# its rest facing. A shot aimed within aim_assist_deg of a lock point goes to
# the point (0 turns the assist off).

@export var ammo: int = 3
@export var reload_time: float = 4.0
@export var hp_damage: float = 80.0
@export var part_damage: float = 120.0
@export var projectile_speed: float = 60.0
@export var max_yaw_deg: float = 60.0
@export var max_pitch_deg: float = 45.0
@export var aim_speed_deg: float = 60.0
@export var aim_assist_deg: float = 3.0
@export var projectile_radius: float = 0.12
@export var max_range: float = 80.0


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, ammo >= 1, "ammo must be at least 1")
	DataValidation.check(errors, reload_time >= 0.0, "reload_time cannot be negative")
	DataValidation.check(errors, projectile_speed > 0.0, "projectile_speed must be above 0")
	DataValidation.check(errors, hp_damage >= 0.0, "hp_damage cannot be negative")
	DataValidation.check(errors, part_damage >= 0.0, "part_damage cannot be negative")
	DataValidation.check(errors, max_yaw_deg >= 0.0 and max_yaw_deg <= 180.0, "max_yaw_deg must be 0 to 180")
	DataValidation.check(errors, max_pitch_deg >= 0.0 and max_pitch_deg <= 85.0, "max_pitch_deg must be 0 to 85")
	DataValidation.check(errors, aim_speed_deg > 0.0, "aim_speed_deg must be above 0")
	DataValidation.check(errors, aim_assist_deg >= 0.0, "aim_assist_deg cannot be negative")
	DataValidation.check(errors, projectile_radius > 0.0, "projectile_radius must be above 0")
	DataValidation.check(errors, max_range > 0.0, "max_range must be above 0")
	return errors
