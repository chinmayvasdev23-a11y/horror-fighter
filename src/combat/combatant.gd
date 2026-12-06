class_name Combatant
extends RefCounted
# Logic for one fighter (technical design §4): clock, action executor, input
# buffer, pools, posture, meter and defence state. Nodes wrap it; tests use it
# directly. tick() advances everything on the fighter's own scaled clock and
# returns that scaled delta.
# Many-armed bosses (D-34, S2.3) own one extra ActionExecutor per arm group, so
# an arm can swing while the body does something else. They tick on the same
# clock and stop with the main executor on stun, posture break and death.
# Breakable parts (S2.6) keep their own HP pools in `parts`.

signal died
signal posture_broken
signal stun_started(duration: float)
signal action_effect(effect_id: StringName)

# Values of vulnerability_tag.
const VULNERABLE_HEAL: StringName = &"heal"
const VULNERABLE_CAST: StringName = &"cast"
const VULNERABLE_DEVICE: StringName = &"device"
const VULNERABLE_CLIMB_REST: StringName = &"climb_rest"

var actor_id: StringName = &""
var team: int = 0
var is_player: bool = false
var stats: CombatantStats

var clock: CombatClock = CombatClock.new()
var executor: ActionExecutor = ActionExecutor.new()
var arm_executors: Dictionary = {}
var parts: PartPools = PartPools.new()
var buffer: InputBuffer
var health: HealthPool
var stamina: ResourcePool
var posture: Posture
var meter: SpecialMeter
var defense: DefenseState

var damage_scale: float = 1.0
var damage_taken_scale: float = 1.0
var posture_damage_scale: float = 1.0
var heal_charges: int = 0
var heal_amount: float = 0.0

var stun_remaining: float = 0.0
# Armour from a boss's motion track (S3.F3), set by its BossBrain while the
# track plays; an action's own armour window comes first.
var track_armor: ArmorWindow = null
var airborne: bool = false
var in_cinematic: bool = false
var cinematic_invulnerable: bool = false
# What the fighter is exposed by right now (a VULNERABLE_* value), or empty.
# Set through set_vulnerability(); PlayerBrain publishes it each step. A boss
# reads it only through Fairness.
var vulnerability_tag: StringName = &""
# The device in use when the tag is VULNERABLE_DEVICE.
var vulnerability_device_id: StringName = &""
# local_time() when the current exposure started, and a count of exposures so
# a repeat of the same tag can be told from the one before it.
var vulnerability_since: float = 0.0
var vulnerability_serial: int = 0

var _chain_count: int = 0
var _last_hurt_time: float = -999.0


func _init(id: StringName = &"fighter", fighter_stats: CombatantStats = null, team_index: int = 0, input_config: InputConfig = null) -> void:
	actor_id = id
	team = team_index
	stats = fighter_stats if fighter_stats != null else CombatantStats.new()
	buffer = InputBuffer.new(input_config)
	health = HealthPool.new(stats.max_hp)
	var d: DefenseConfig = stats.defense_or_default()
	health.regain_window = d.regain_window
	health.regain_ratio = d.regain_ratio
	stamina = ResourcePool.new(stats.max_stamina, stats.stamina_regen_delay, stats.stamina_regen_rate)
	posture = Posture.new(stats.posture_or_default())
	meter = SpecialMeter.new(stats.meter_or_default())
	defense = DefenseState.new(d)
	damage_scale = stats.damage_scale
	damage_taken_scale = stats.damage_taken_scale
	heal_charges = stats.heal_charges
	heal_amount = stats.heal_amount
	# Bound methods, not lambdas: a lambda using self would hold a strong
	# reference to this RefCounted and leak it through the cycle.
	health.died.connect(_on_health_died)
	posture.broken.connect(_on_posture_broken)
	executor.effect_triggered.connect(_on_action_effect)


func apply_scaling(hp_mult: float, damage_mult: float, posture_mult: float) -> void:
	health.set_max(stats.max_hp * hp_mult, true)
	damage_scale = stats.damage_scale * damage_mult
	posture.max_value = posture.config.max_posture * posture_mult


func local_time() -> float:
	return clock.local_time


func is_dead() -> bool:
	return health.is_dead()


func is_stunned() -> bool:
	return stun_remaining > 0.0 or posture.is_broken


func is_deflecting() -> bool:
	return executor.state.deflect_open


func is_guarding() -> bool:
	return executor.state.guard_open


func tick(real_dt: float) -> float:
	var dt: float = clock.advance(real_dt)
	if dt <= 0.0:
		return 0.0
	executor.tick(dt)
	for key: Variant in arm_executors.keys():
		var arm: ActionExecutor = arm_executors[key]
		arm.tick(dt)
	buffer.tick(dt)
	health.tick(dt)
	stamina.regen_mult = stats.guard_stamina_regen_mult if is_guarding() else 1.0
	stamina.tick(dt)
	posture.tick(dt, health.ratio())
	meter.tick(dt)
	if stun_remaining > 0.0:
		stun_remaining = maxf(0.0, stun_remaining - dt)
		if stun_remaining <= 0.0:
			buffer.end_stun()
	return dt


func start_action(def: ActionDefinition) -> bool:
	# Starts an action if resources allow. Deflect presses apply the mash
	# decay to the new action's deflect window.
	if def == null or is_dead():
		return false
	if def.stamina_cost > 0.0 and not stamina.try_spend(def.stamina_cost):
		return false
	if def.meter_cost > 0.0 and not meter.spend(def.meter_cost):
		return false
	executor.deflect_window_scale = 1.0
	if def.has_tag("deflect"):
		defense.on_deflect_pressed(local_time())
		executor.deflect_window_scale = defense.window_scale_for_current()
	executor.start(def)
	return true


func ensure_arm(group_id: StringName) -> ActionExecutor:
	if not arm_executors.has(group_id):
		arm_executors[group_id] = ActionExecutor.new()
	var ex: ActionExecutor = arm_executors[group_id]
	return ex


func arm_executor(group_id: StringName) -> ActionExecutor:
	if not arm_executors.has(group_id):
		return null
	var ex: ActionExecutor = arm_executors[group_id]
	return ex


func all_executors() -> Array[ActionExecutor]:
	var out: Array[ActionExecutor] = [executor]
	for key: Variant in arm_executors.keys():
		var ex: ActionExecutor = arm_executors[key]
		out.append(ex)
	return out


# Starts an action on one arm group. Arms pay no stamina or meter: the body's
# action economy is unchanged by how many arms swing.
func start_arm_action(group_id: StringName, def: ActionDefinition) -> bool:
	if def == null or not can_act():
		return false
	var ex: ActionExecutor = ensure_arm(group_id)
	ex.start(def)
	return true


func stop_all(reason: StringName = ActionExecutor.END_INTERRUPTED) -> void:
	executor.stop(reason)
	for key: Variant in arm_executors.keys():
		var ex: ActionExecutor = arm_executors[key]
		ex.stop(reason)


func can_act() -> bool:
	return not is_dead() and not is_stunned() and not in_cinematic


func begin_stun(duration: float) -> void:
	if duration <= 0.0:
		return
	stun_remaining = maxf(stun_remaining, duration)
	stop_all(ActionExecutor.END_INTERRUPTED)
	buffer.begin_stun(stun_remaining)
	stun_started.emit(stun_remaining)


func stun_chain_count(now: float) -> int:
	# Consecutive hits within HitFeel.STUN_CHAIN_WINDOW of each other.
	if now - _last_hurt_time <= HitFeel.STUN_CHAIN_WINDOW:
		_chain_count += 1
	else:
		_chain_count = 0
	_last_hurt_time = now
	return _chain_count


# Publishes what the fighter is exposed by (empty tag: nothing). The same tag
# and device as before keeps the running exposure; `restart` begins a new one
# anyway (the same action started again with no gap).
func set_vulnerability(tag: StringName, device_id: StringName = &"", restart: bool = false) -> void:
	if tag == &"":
		vulnerability_tag = &""
		vulnerability_device_id = &""
		return
	if not restart and tag == vulnerability_tag and device_id == vulnerability_device_id:
		return
	vulnerability_tag = tag
	vulnerability_device_id = device_id
	vulnerability_since = local_time()
	vulnerability_serial += 1


func use_heal() -> bool:
	if heal_charges <= 0 or is_dead():
		return false
	heal_charges -= 1
	health.heal(heal_amount)
	return true


func _on_health_died() -> void:
	stop_all(ActionExecutor.END_INTERRUPTED)
	died.emit()


func _on_posture_broken() -> void:
	# A posture break staggers: the action stops and buffered input is dropped.
	stop_all(ActionExecutor.END_INTERRUPTED)
	buffer.begin_stun(posture.break_remaining)
	posture_broken.emit()


func _on_action_effect(_action: ActionDefinition, effect_id: StringName) -> void:
	# Built-in effects; anything else is for listeners (projectiles, summons).
	if effect_id == &"heal":
		use_heal()
	action_effect.emit(effect_id)
