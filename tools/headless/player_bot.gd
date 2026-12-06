class_name PlayerBot
extends RefCounted
# A scripted player for headless fights (S3.11, and the bot playtests of S3.16).
# It drives a PlayerBrain through its PlayerIntent, so every rule the player
# lives by (input buffer, stamina, cancel windows, defence) applies to it.
#
# Behaviour list. The card leaves the list to the brief, which has none yet;
# this is the list built here, in the order the bot decides:
#   1. Prompts. When a special's prompt is open (a brace, the resonance) it
#      presses the prompt's action after `prompt_reaction` seconds; in a
#      clash it presses after `clash_reaction`.
#   2. Target. The nearest living enemy, with lock-on on it.
#   3. Defence. Every enemy attack that will hit within reach is a threat.
#      After `reaction_time` (plus jitter) the bot picks one answer for it:
#      ignore it (`mistake_chance`), deflect (`deflect_share`, or when
#      stamina is short), otherwise dodge sideways and back. It presses
#      shortly before the first active frame (`dodge_lead`, `deflect_lead`,
#      each off by up to `timing_error`). A threat that is already active when
#      the reaction ends is taken.
#   4. Heal below `heal_below` of max HP, when no hit is about to land.
#   5. Special when the meter is full and the target is in reach.
#   6. Attack. Walk to `strike_range` of the target's nearest hurt capsule,
#      chain light attacks and throw a heavy as every fourth, only when the
#      next hit will not land before the attack is out (`attack_commit`).
#   Skipped on purpose: climbing, jumping, arena devices and mounted weapons
#   (it never presses jump or interact), so a climbable boss is only partly
#   tested (`BalanceFight` flags it).
# Every roll uses the bot's DeterministicRng: the same seed plays the same
# fight.

enum Plan { NONE, IGNORE, DODGE, DEFLECT }

var brain: PlayerBrain
var rng: DeterministicRng

var reaction_time: float = 0.22
var reaction_jitter: float = 0.08
var prompt_reaction: float = 0.12
var clash_reaction: float = 0.15
var deflect_share: float = 0.3
var mistake_chance: float = 0.12
var heal_below: float = 0.4
var strike_range: float = 1.6
var special_range: float = 1.8
var timing_error: float = 0.05
var dodge_lead: float = 0.11
var deflect_lead: float = 0.07
var guard_hold: float = 0.3
var attack_commit: float = 0.6
var low_stamina: float = 18.0

var _clock: float = 0.0
var _plan: Plan = Plan.NONE
var _threat_key: String = ""
var _react_at: float = 0.0
var _lead: float = 0.0
var _fired: bool = false
var _side: float = 1.0
var _guard_until: float = -1.0
var _heal_ready_at: float = 0.0
var _attacks: int = 0
var _prompt_name: StringName = &""
var _prompt_since: float = -1.0
var _prompt_delay: float = 0.0
var _prompt_pressed: bool = false
var _clash_since: float = -1.0
var _clash_delay: float = 0.0
var _clash_pressed: bool = false


func _init(player_brain: PlayerBrain = null, generator: DeterministicRng = null) -> void:
	brain = player_brain
	rng = generator if generator != null else DeterministicRng.new(1)


# Call once per tick, before CombatSimulation.step(). `runner` may be null.
func think(player: SimFighter, sim: CombatSimulation, runner: SpecialRunner, dt: float) -> void:
	_clock += dt
	var c: Combatant = player.combatant
	var intent: PlayerIntent = brain.intent
	intent.clear_all()
	_answer_prompts(player, runner)
	if c.is_dead() or c.in_cinematic:
		return
	var target: SimFighter = sim.nearest_enemy(player)
	if target == null:
		brain.has_lock = false
		return
	brain.has_lock = true
	brain.lock_point = target.position() + Vector3.UP * 1.2
	if _clock < _guard_until:
		intent.hold(InputActions.GUARD)
		return
	var threat: Dictionary = _find_threat(player, sim)
	if _defend(player, threat, intent):
		return
	var ttl: float = INF
	if not threat.is_empty():
		var due: float = threat["ttl"]
		ttl = due
	if _heal(c, ttl, intent):
		return
	var gap: float = gap_to(player, target)
	_walk(player, target, gap, intent)
	_strike(c, gap, ttl, intent)


# The horizontal distance from the player to the target's nearest hurt capsule.
static func gap_to(player: SimFighter, target: SimFighter) -> float:
	var best: float = player.distance_to(target)
	var capsules: Array[WorldCapsule] = target.hurt_target().capsules
	if capsules.is_empty():
		return best
	best = INF
	for capsule: WorldCapsule in capsules:
		var near: Vector3 = CombatGeometry.closest_point_on_segment(player.position(), capsule.a, capsule.b)
		var d: float = CombatGeometry.horizontal_distance(player.position(), near) - capsule.radius
		best = minf(best, d)
	return maxf(best, 0.0)


# How far from its root an action can reach, from its sweeps, plus what it
# moves the attacker (a lunge) and a margin for the player's own body.
static func reach_of(action: ActionDefinition) -> float:
	var reach: float = 0.0
	for s: SweptVolume in action.sweeps:
		match s.mode:
			SweptVolume.Mode.THRUST:
				var far: float = maxf(Vector2(s.start_offset.x, s.start_offset.z).length(), Vector2(s.end_offset.x, s.end_offset.z).length())
				reach = maxf(reach, far + s.radius)
			SweptVolume.Mode.SOCKETS:
				reach = maxf(reach, 4.0)
			_:
				reach = maxf(reach, s.outer_radius + s.radius)
	if action.move_speed > 0.0:
		var end_at: float = action.move_end if action.move_end >= 0.0 else action.total_duration
		reach += action.move_speed * maxf(0.0, end_at - action.move_start)
	return reach + 1.0


# The enemy attack that will land first within reach: {"key", "ttl", "attacker"};
# empty when none. ttl is the time to its next active frame.
func _find_threat(player: SimFighter, sim: CombatSimulation) -> Dictionary:
	var best: Dictionary = {}
	var best_ttl: float = INF
	for enemy: SimFighter in sim.enemies_of(player):
		var ec: Combatant = enemy.combatant
		if ec.in_cinematic:
			continue
		var index: int = 0
		for ex: ActionExecutor in ec.all_executors():
			index += 1
			if not ex.is_running() or ex.action.payload == null or not ex.action.has_active_windows():
				continue
			if enemy.distance_to(player) > reach_of(ex.action):
				continue
			var ttl: float = INF
			for w: ActiveWindow in ex.action.active_windows:
				if w.start >= ex.time - 0.02:
					ttl = minf(ttl, w.start - ex.time)
			if ttl == INF or ttl >= best_ttl:
				continue
			best_ttl = ttl
			best = {"key": "%s:%d:%d" % [enemy.id, index, ex.run_serial], "ttl": ttl, "attacker": enemy}
	return best


func _defend(player: SimFighter, threat: Dictionary, intent: PlayerIntent) -> bool:
	if threat.is_empty():
		_threat_key = ""
		return false
	var key: String = threat["key"]
	var c: Combatant = player.combatant
	if key != _threat_key:
		_threat_key = key
		_plan = _roll_plan(c)
		var jitter: float = rng.float_range(-reaction_jitter, reaction_jitter)
		_react_at = _clock + maxf(0.0, reaction_time + jitter)
		var lead: float = deflect_lead if _plan == Plan.DEFLECT else dodge_lead
		_lead = maxf(0.0, lead + rng.float_range(-timing_error, timing_error))
		_fired = false
	if _plan == Plan.IGNORE or _plan == Plan.NONE or _fired or _clock < _react_at:
		return false
	var ttl: float = threat["ttl"]
	if ttl > _lead:
		return false
	if not c.can_act():
		return false
	_fired = true
	if _plan == Plan.DEFLECT:
		intent.press(InputActions.GUARD)
		_guard_until = _clock + guard_hold
		return true
	var attacker: SimFighter = threat["attacker"]
	var away: Vector3 = -player.direction_to(attacker)
	var side: Vector3 = Vector3.UP.cross(away) * _side
	_side = -_side
	var heading: Vector3 = (away * 0.5 + side * 0.85).normalized()
	intent.move = Vector2(heading.x, -heading.z)
	intent.press(InputActions.DODGE)
	return true


func _roll_plan(c: Combatant) -> Plan:
	if rng.chance(mistake_chance):
		return Plan.IGNORE
	if c.stamina.value < low_stamina or rng.chance(deflect_share):
		return Plan.DEFLECT
	return Plan.DODGE


func _heal(c: Combatant, ttl: float, intent: PlayerIntent) -> bool:
	if c.heal_charges <= 0 or c.health.ratio() >= heal_below or _clock < _heal_ready_at:
		return false
	if ttl < 1.2 or c.executor.is_running() or not c.can_act():
		return false
	_heal_ready_at = _clock + 2.5
	intent.press(InputActions.HEAL)
	return true


func _walk(player: SimFighter, target: SimFighter, gap: float, intent: PlayerIntent) -> void:
	if gap <= strike_range:
		return
	var heading: Vector3 = player.direction_to(target)
	intent.move = Vector2(heading.x, -heading.z)


func _strike(c: Combatant, gap: float, ttl: float, intent: PlayerIntent) -> void:
	if gap > strike_range + 0.3 or not c.can_act() or ttl < attack_commit:
		return
	var ex: ActionExecutor = c.executor
	var moveset: MovesetDefinition = brain.moveset
	var idle: bool = not ex.is_running()
	var special: SpecialDefinition = moveset.special
	if special != null and idle and gap <= special_range and c.meter.can_spend(special.opener.meter_cost):
		intent.press(InputActions.SPECIAL)
		return
	var heavy: bool = _attacks % 4 == 3 and moveset.heavy != null
	var next: ActionDefinition = moveset.heavy if heavy else moveset.light_chain[0]
	if c.stamina.value < next.stamina_cost:
		return
	var tags: PackedStringArray = PackedStringArray(["heavy" if heavy else "light"])
	if idle or ex.can_cancel_into(tags):
		intent.press(InputActions.ATTACK_HEAVY if heavy else InputActions.ATTACK_LIGHT)
		_attacks += 1


func _answer_prompts(player: SimFighter, runner: SpecialRunner) -> void:
	if runner == null:
		return
	var open: StringName = &""
	if runner.stage != null and runner.is_locked():
		open = runner.stage.open_prompt
	if open == &"":
		_prompt_name = &""
		_prompt_since = -1.0
	elif open != _prompt_name:
		_prompt_name = open
		_prompt_since = _clock
		_prompt_delay = maxf(0.0, prompt_reaction + rng.float_range(-0.04, 0.04))
		_prompt_pressed = false
	elif not _prompt_pressed and _clock - _prompt_since >= _prompt_delay:
		_prompt_pressed = true
		runner.press(open)
	if not runner.in_clash():
		_clash_since = -1.0
		return
	if _clash_since < 0.0:
		_clash_since = _clock
		_clash_delay = maxf(0.0, clash_reaction + rng.float_range(-0.05, 0.05))
		_clash_pressed = false
	elif not _clash_pressed and _clock - _clash_since >= _clash_delay:
		_clash_pressed = true
		runner.press_clash(player.id)
