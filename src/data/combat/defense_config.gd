class_name DefenseConfig
extends Resource
# Defence timings (D-05). Times in seconds.

@export_group("Deflect")
@export var deflect_window: float = 0.18
@export var deflect_min_window: float = 0.10
@export var deflect_mash_interval: float = 0.4
@export var deflect_mash_steps: int = 3
@export var deflect_attacker_posture_mult: float = 1.5
@export var deflect_defender_posture_mult: float = 0.25
@export var just_parry_meter: float = 14.0

@export_group("Dodge")
@export var dodge_invuln: float = 0.22
@export var dodge_perfect: float = 0.16
@export var dodge_attack_unlock: float = 0.37
@export var dodge_redodge_unlock: float = 0.453
@export var dodge_total: float = 0.5
@export var dodge_stamina: float = 14.0
@export var perfect_dodge_slow_scale: float = 0.5
@export var perfect_dodge_slow_time: float = 0.25
@export var perfect_dodge_meter: float = 8.0

@export_group("Guard")
@export var guard_posture_mult: float = 0.5
@export var regain_window: float = 4.0
@export_range(0.0, 1.0, 0.01) var regain_ratio: float = 0.6
@export var guard_break_stun: float = 1.2


func deflect_window_for(mash_level: int) -> float:
	var steps: int = maxi(deflect_mash_steps, 1)
	var level: int = clampi(mash_level, 0, steps)
	return deflect_window - (deflect_window - deflect_min_window) * (float(level) / float(steps))


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, deflect_min_window <= deflect_window, "deflect_min_window exceeds deflect_window")
	DataValidation.check(errors, dodge_perfect <= dodge_invuln, "dodge_perfect exceeds dodge_invuln")
	DataValidation.check(errors, dodge_invuln <= dodge_attack_unlock, "attacks unlock before invulnerability ends")
	DataValidation.check(errors, dodge_attack_unlock <= dodge_redodge_unlock, "re-dodge unlocks before attacks")
	DataValidation.check(errors, dodge_redodge_unlock <= dodge_total, "re-dodge unlocks after the dodge ends")
	return errors
