class_name ResourcePool
extends RefCounted
# A refilling resource such as stamina (technical design §4.9). Regeneration
# starts regen_delay seconds after the last spend. try_spend() allows an
# overdraw down to zero as long as something is left, the usual soulslike
# rule that a last action is always possible.

signal emptied

var value: float = 100.0
var max_value: float = 100.0
var regen_delay: float = 0.6
var regen_rate: float = 45.0
var regen_mult: float = 1.0

var _since_spend: float = 999.0


func _init(maximum: float = 100.0, delay: float = 0.6, rate: float = 45.0) -> void:
	max_value = maxf(maximum, 0.0)
	value = max_value
	regen_delay = delay
	regen_rate = rate


func ratio() -> float:
	return value / max_value if max_value > 0.0 else 0.0


func is_empty() -> bool:
	return value <= 0.0


func try_spend(amount: float) -> bool:
	if amount <= 0.0:
		return true
	if value <= 0.0:
		return false
	drain(amount)
	return true


func drain(amount: float) -> void:
	if amount <= 0.0:
		return
	var was_positive: bool = value > 0.0
	value = maxf(0.0, value - amount)
	_since_spend = 0.0
	if was_positive and value <= 0.0:
		emptied.emit()


func restore(amount: float) -> void:
	value = minf(max_value, value + maxf(amount, 0.0))


func fill() -> void:
	value = max_value


func set_max(new_max: float, keep_ratio: bool = true) -> void:
	var r: float = ratio()
	max_value = maxf(new_max, 0.0)
	value = max_value * r if keep_ratio else minf(value, max_value)


func tick(dt: float) -> void:
	_since_spend += dt
	if _since_spend >= regen_delay and value < max_value:
		value = minf(max_value, value + regen_rate * regen_mult * dt)
