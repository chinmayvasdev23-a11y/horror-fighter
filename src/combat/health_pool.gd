class_name HealthPool
extends RefCounted
# Health with a recoverable "regain" segment (technical design §4.9, A3's
# Lies of P pattern). Chip damage taken while guarding becomes regain: dealing
# damage within regain_window seconds wins back regain_ratio of the damage
# dealt, up to the regain amount. An unguarded hit forfeits the regain.

signal died

var hp: float = 100.0
var max_hp: float = 100.0
var regain: float = 0.0
var regain_window: float = 4.0
var regain_ratio: float = 0.6

var _regain_timer: float = 0.0


func _init(maximum: float = 100.0) -> void:
	max_hp = maxf(maximum, 1.0)
	hp = max_hp


func ratio() -> float:
	return hp / max_hp


func is_dead() -> bool:
	return hp <= 0.0


func damage(amount: float, recoverable: bool = false) -> float:
	# Returns the damage actually applied.
	if amount <= 0.0 or hp <= 0.0:
		return 0.0
	var dealt: float = minf(hp, amount)
	hp -= dealt
	if recoverable:
		regain = minf(regain + dealt, max_hp - hp)
		_regain_timer = regain_window
	else:
		regain = 0.0
		_regain_timer = 0.0
	if hp <= 0.0:
		hp = 0.0
		regain = 0.0
		died.emit()
	return dealt


func on_dealt_damage(amount: float) -> float:
	# Call when this fighter damages someone; returns the HP won back.
	if regain <= 0.0 or _regain_timer <= 0.0 or hp <= 0.0:
		return 0.0
	var gain: float = minf(regain, amount * regain_ratio)
	hp = minf(max_hp, hp + gain)
	regain -= gain
	return gain


func heal(amount: float) -> float:
	if hp <= 0.0 or amount <= 0.0:
		return 0.0
	var before: float = hp
	hp = minf(max_hp, hp + amount)
	regain = maxf(0.0, minf(regain, max_hp - hp))
	return hp - before


func set_max(new_max: float, keep_ratio: bool = true) -> void:
	var r: float = ratio()
	max_hp = maxf(new_max, 1.0)
	hp = max_hp * r if keep_ratio else minf(hp, max_hp)


func tick(dt: float) -> void:
	if _regain_timer > 0.0:
		_regain_timer -= dt
		if _regain_timer <= 0.0:
			_regain_timer = 0.0
			regain = 0.0
