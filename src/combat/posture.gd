class_name Posture
extends RefCounted
# Posture (technical design §4.8). Rises with blocked and deflected hits;
# breaking it staggers the owner for break_duration and then resets to 0.
# Decay starts regen_delay seconds after the last increase and slows as HP
# falls below low_hp_threshold, down to low_hp_min_factor at 0 HP.

signal broken
signal recovered

var config: PostureConfig
var value: float = 0.0
var max_value: float = 100.0
var regen_mult: float = 1.0
var is_broken: bool = false
var break_remaining: float = 0.0
var immune: bool = false

var _since_add: float = 999.0


func _init(cfg: PostureConfig = null) -> void:
	config = cfg if cfg != null else PostureConfig.new()
	max_value = config.max_posture


func ratio() -> float:
	return value / max_value if max_value > 0.0 else 0.0


func add(amount: float, from_deflect: bool = false) -> bool:
	# Returns true when this addition broke posture.
	if is_broken or amount <= 0.0:
		return false
	value = minf(max_value, value + amount)
	_since_add = 0.0
	if value >= max_value - 0.0001:
		if immune or (from_deflect and not config.can_break_from_deflect):
			value = max_value - 0.01
			return false
		is_broken = true
		break_remaining = config.break_duration
		broken.emit()
		return true
	return false


func hp_factor(hp_ratio: float) -> float:
	if hp_ratio >= config.low_hp_threshold or config.low_hp_threshold <= 0.0:
		return 1.0
	return lerpf(config.low_hp_min_factor, 1.0, clampf(hp_ratio / config.low_hp_threshold, 0.0, 1.0))


func tick(dt: float, hp_ratio: float = 1.0) -> void:
	if is_broken:
		break_remaining -= dt
		if break_remaining <= 0.0:
			is_broken = false
			break_remaining = 0.0
			value = 0.0
			recovered.emit()
		return
	_since_add += dt
	if _since_add >= config.regen_delay and value > 0.0:
		value = maxf(0.0, value - config.regen_rate * regen_mult * hp_factor(hp_ratio) * dt)


func reset() -> void:
	value = 0.0
	is_broken = false
	break_remaining = 0.0
	_since_add = 999.0
