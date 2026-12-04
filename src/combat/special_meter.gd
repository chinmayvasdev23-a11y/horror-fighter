class_name SpecialMeter
extends RefCounted
# Special meter with per-category staleness (D-08, A4 §4).
#   freshness  F_m = max(freshness_min, freshness_ratio ^ S_m)
#   gain       dM  = base_gain(m) * F_m * M_state   (hit 1.0, block 0.35, whiff 0)
#   staleness  on hit S_m += 1.0, on block S_m += 0.5 (capped at staleness_max);
#              every other category recovers 0.5 at the same time
#   just parry +14 meter and every S_k -= 1.5
#   hurt       +3 when the hit was not blocked
#   decay      S_m -= 0.15/s once 2 s have passed since m last landed
#   overcharge up to 130; the part above 100 drains at 2/s
# Staleness ticks once per attack command, not per hitbox (A4 risk 4): call
# on_action_landed once per action instance.

signal changed(value: float, gained: float, category: int, tier: int)

enum Tier { FRESH, STALE, SPENT }

const TRACKED := [
	ActionDefinition.Category.LIGHT,
	ActionDefinition.Category.HEAVY,
	ActionDefinition.Category.DASH,
	ActionDefinition.Category.THROW,
	ActionDefinition.Category.TOOL,
]
const HISTORY_LENGTH: int = 4

var config: MeterConfig
var value: float = 0.0
var staleness: Dictionary = {}
var history: Array[int] = []

var _clock: float = 0.0
var _last_landed: Dictionary = {}


func _init(cfg: MeterConfig = null) -> void:
	config = cfg if cfg != null else MeterConfig.new()
	for c: int in TRACKED:
		staleness[c] = 0.0
		_last_landed[c] = -999.0


func base_gain(category: int) -> float:
	match category:
		ActionDefinition.Category.LIGHT:
			return config.gain_light
		ActionDefinition.Category.HEAVY:
			return config.gain_heavy
		ActionDefinition.Category.DASH:
			return config.gain_dash
		ActionDefinition.Category.THROW:
			return config.gain_throw
		ActionDefinition.Category.TOOL:
			return config.gain_tool
	return 0.0


func staleness_of(category: int) -> float:
	return float(staleness.get(category, 0.0))


func freshness(category: int) -> float:
	return maxf(config.freshness_min, pow(config.freshness_ratio, staleness_of(category)))


func tier_of(category: int) -> Tier:
	var s: float = staleness_of(category)
	if s < 1.0:
		return Tier.FRESH
	if s < 3.0:
		return Tier.STALE
	return Tier.SPENT


func on_action_landed(category: int, blocked: bool) -> float:
	if config.time_based or not staleness.has(category):
		return 0.0
	var tier: Tier = tier_of(category)
	var state_mult: float = config.block_mult if blocked else 1.0
	var gain: float = base_gain(category) * freshness(category) * state_mult
	var use: float = config.block_use if blocked else config.hit_use
	for c: int in TRACKED:
		if c == category:
			staleness[c] = minf(config.staleness_max, staleness_of(c) + use)
		else:
			staleness[c] = maxf(0.0, staleness_of(c) - config.other_recovery)
	_last_landed[category] = _clock
	history.append(category)
	while history.size() > HISTORY_LENGTH:
		history.remove_at(0)
	_add(gain, category, tier)
	return gain


func on_whiff(_category: int) -> float:
	return 0.0


func on_just_parry() -> float:
	for c: int in TRACKED:
		staleness[c] = maxf(0.0, staleness_of(c) - config.just_parry_cleanse)
	_add(config.just_parry_gain, -1, Tier.FRESH)
	return config.just_parry_gain


func on_hurt(blocked: bool) -> float:
	if blocked:
		return 0.0
	_add(config.hurt_gain, -1, Tier.FRESH)
	return config.hurt_gain


func add_flat(amount: float) -> void:
	_add(amount, -1, Tier.FRESH)


func can_spend(cost: float) -> bool:
	return value >= cost - 0.0001


func spend(cost: float) -> bool:
	if not can_spend(cost):
		return false
	value = maxf(0.0, value - cost)
	changed.emit(value, -cost, -1, Tier.FRESH)
	return true


func refund(amount: float) -> void:
	_add(amount, -1, Tier.FRESH)


func tick(dt: float) -> void:
	_clock += dt
	for c: int in TRACKED:
		var since: float = _clock - float(_last_landed[c])
		if since > config.decay_grace and staleness_of(c) > 0.0:
			staleness[c] = maxf(0.0, staleness_of(c) - config.decay_rate * dt)
	if value > config.cap:
		value = maxf(config.cap, value - config.overcharge_decay * dt)
	if config.time_based and config.gain_per_second > 0.0:
		_add(config.gain_per_second * dt, -1, Tier.FRESH)


func reset() -> void:
	value = 0.0
	history.clear()
	for c: int in TRACKED:
		staleness[c] = 0.0
		_last_landed[c] = -999.0


func _add(amount: float, category: int, tier: Tier) -> void:
	if amount <= 0.0:
		return
	var before: float = value
	value = minf(config.overcharge_cap, value + amount)
	changed.emit(value, value - before, category, tier)
