class_name PostureConfig
extends Resource
# Posture (technical design §4.8). Bosses: 6 s delay before decay, slower
# decay below 50% HP. Players: 1 s delay; deflects never break the player.

@export var max_posture: float = 100.0
@export var regen_delay: float = 6.0
@export var regen_rate: float = 12.0
@export_range(0.0, 1.0, 0.01) var low_hp_threshold: float = 0.5
@export_range(0.0, 1.0, 0.01) var low_hp_min_factor: float = 0.35
@export var break_duration: float = 3.0
@export var can_break_from_deflect: bool = true


static func player_default() -> PostureConfig:
	var p: PostureConfig = PostureConfig.new()
	p.max_posture = 100.0
	p.regen_delay = 1.0
	p.regen_rate = 30.0
	p.can_break_from_deflect = false
	p.break_duration = 1.2
	return p


func validate() -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, max_posture > 0.0, "max_posture must be above 0")
	DataValidation.check(errors, regen_rate >= 0.0, "regen_rate cannot be negative")
	return errors
