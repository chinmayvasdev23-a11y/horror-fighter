class_name BalanceFight
extends RefCounted
# One headless fight of the balance simulator (S3.11): the player bot against
# an encounter, in the same simulation the game runs, stepped at 60 Hz with no
# scene tree. It reports what the balance work needs: time to kill, damage
# taken and dealt, specials landed per side, the player's meter cadence, hits
# by outcome and by move, and when each phase began.
#
# The player's power follows the boss's position in the run (D-10): the same
# count N scales the boss (Encounter) and the player (RunScaling.player_
# multipliers: damage and max HP). `rank` is that count for the player and
# defaults to `boss_index`.
#
# What it leaves out, so results can be read honestly:
#   - the bot never climbs and never uses devices (PlayerBot), so a climbable
#     boss is flagged `partial` and the arena's devices are counted in
#     `devices_ignored`;
#   - until S3.F3, a live fight is run as plain ground fighting for every
#     boss (no colossus track, no crawler, no hover), as in the headless
#     encounter this runs;
#   - arena swaps and phase transition sequences are not played: the fight
#     goes on in place and a waiting transition is finished at once.

const TICK: float = 1.0 / 60.0
const SCHEMA_VERSION: int = 1
const OUTCOME_TIMEOUT: StringName = &"timeout"
const PLAYER_ID: StringName = &"player"

var definition: EncounterDefinition
var roster: Dictionary = {}
var boss_index: int = 0
var rank: int = -1
var run_seed: int = 1
var max_seconds: float = 240.0
var scaling: ScalingConfig = ScalingConfig.new()
# Set before run() to change the bot (PlayerBot members).
var bot_settings: Dictionary = {}

var sim: CombatSimulation
var player: SimFighter
var fight: Encounter
var runner: SpecialRunner
var bot: PlayerBot

var _player_brain: PlayerBrain
var _last_hp: float = 0.0
var _last_boss_hp: float = 0.0
var _taken: float = 0.0
var _healed: float = 0.0
var _dealt: float = 0.0
var _meter_gained: float = 0.0
var _meter_was_full: bool = false
var _meter_full_times: Array[float] = []
var _special_times: Array[float] = []
var _boss_special_times: Array[float] = []
var _bursts: Dictionary = {"player": 0, "boss": 0}
var _clashes: int = 0
var _clash_wins: int = 0
var _hits: Dictionary = {}
var _by_move: Dictionary = {}
var _phase_times: Array = []
var _parts_broken: int = 0
var _heals_at_start: int = 0


func _init(encounter: EncounterDefinition = null, bosses: Dictionary = {}, index: int = 0, seed_of_run: int = 1) -> void:
	definition = encounter
	roster = bosses
	boss_index = index
	run_seed = seed_of_run


# Plays the fight and returns its report (a Dictionary that survives
# JSON.stringify).
func run() -> Dictionary:
	start()
	var limit: int = int(max_seconds / TICK)
	for i: int in limit:
		step()
		if fight.is_over():
			break
	return finish()


# Builds the simulation, the player and the encounter, and starts the fight.
# run() is start(), step() until the fight ends or `max_seconds` pass, and
# finish(); the bot playtests of S3.16 call them one by one to capture frames.
func start() -> void:
	sim = CombatSimulation.new()
	var stats: CombatantStats = PlaceholderMoves.player_stats()
	var c: Combatant = Combatant.new(PLAYER_ID, stats, 0)
	c.is_player = true
	var power: Dictionary = RunScaling.player_multipliers(scaling, rank if rank >= 0 else boss_index)
	c.apply_scaling(float(power["hp"]), float(power["damage"]), 1.0)
	player = SimFighter.new(PLAYER_ID, 0, c)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.set_position(Vector3(0.0, 0.0, 3.0))
	player.xform_prev = player.xform
	_player_brain = PlayerBrain.new(PlaceholderMoves.player_moveset(), stats.defense_or_default())
	player.brain = _player_brain
	sim.add(player)
	bot = PlayerBot.new(_player_brain, DeterministicRng.new(DeterministicRng.derive(run_seed, ["bot", String(definition.encounter_id), boss_index])))
	for key: Variant in bot_settings.keys():
		bot.set(str(key), bot_settings[key])
	fight = Encounter.new(definition, roster, sim, scaling, boss_index, run_seed, 0)
	runner = SpecialRunner.new(sim)
	runner.phase_provider = fight.main_phase
	runner.register_special(PLAYER_ID, _player_brain.moveset.special)
	fight.actor_spawned.connect(_on_spawned)
	fight.phase_changed.connect(_on_phase_changed)
	fight.phase_transition_started.connect(_on_transition_started)
	runner.confirmed.connect(_on_confirmed)
	runner.burst_landed.connect(_on_burst)
	runner.clash_ended.connect(_on_clash_ended)
	c.meter.changed.connect(_on_meter_changed)
	var errors: PackedStringArray = fight.start(player)
	for e: String in errors:
		push_error("BalanceFight %s: %s" % [definition.encounter_id, e])
	fight.finish_intro()
	_last_hp = c.health.hp
	_last_boss_hp = _boss_hp()
	_heals_at_start = c.heal_charges
	_hits = {"player": _empty_hits(), "boss": _empty_hits()}


# One 60 Hz step: the bot decides, the simulation steps, specials and the
# encounter follow.
func step() -> void:
	bot.think(player, sim, runner, TICK)
	var results: Array[HitResult] = sim.step(TICK)
	_count(results)
	runner.step(results, TICK)
	fight.step(TICK)
	_sample()


func _empty_hits() -> Dictionary:
	return {"landed": 0, "deflected": 0, "guarded": 0, "evaded": 0, "armoured": 0, "posture_broken": 0}


# --- Counting ----------------------------------------------------------------------

func _count(results: Array[HitResult]) -> void:
	for r: HitResult in results:
		var attacker: SimFighter = sim.get_fighter(r.attacker_id)
		if attacker == null:
			continue
		var side: String = "player" if attacker.team == 0 else "boss"
		var hits: Dictionary = _hits[side]
		match r.outcome:
			HitResult.Outcome.HIT, HitResult.Outcome.KILLED:
				hits["landed"] = int(hits["landed"]) + 1
			HitResult.Outcome.POSTURE_BROKEN:
				hits["landed"] = int(hits["landed"]) + 1
				hits["posture_broken"] = int(hits["posture_broken"]) + 1
			HitResult.Outcome.DEFLECTED:
				hits["deflected"] = int(hits["deflected"]) + 1
			HitResult.Outcome.GUARDED, HitResult.Outcome.GUARD_BROKEN:
				hits["guarded"] = int(hits["guarded"]) + 1
			HitResult.Outcome.EVADED, HitResult.Outcome.PERFECT_EVADE:
				hits["evaded"] = int(hits["evaded"]) + 1
			HitResult.Outcome.ARMORED:
				hits["armoured"] = int(hits["armoured"]) + 1
		if r.part_broken:
			_parts_broken += 1
		if side == "boss" and r.landed():
			var row: Dictionary = _by_move.get(String(r.action_id), {"hits": 0, "damage": 0.0})
			row["hits"] = int(row["hits"]) + 1
			row["damage"] = float(row["damage"]) + r.hp_damage
			_by_move[String(r.action_id)] = row


# Player HP lost and regained, boss HP lost, and the meter being full, once per
# tick. HP changes caused by specials (the sequence's damage steps) are
# included, which a count of hits would miss.
func _sample() -> void:
	var c: Combatant = player.combatant
	var hp: float = c.health.hp
	if hp < _last_hp:
		_taken += _last_hp - hp
	elif hp > _last_hp:
		_healed += hp - _last_hp
	_last_hp = hp
	var boss_hp: float = _boss_hp()
	if boss_hp < _last_boss_hp:
		_dealt += _last_boss_hp - boss_hp
	_last_boss_hp = boss_hp
	var cost: float = _player_brain.moveset.special.opener.meter_cost
	var full: bool = c.meter.value >= cost - 0.001
	if full and not _meter_was_full:
		_meter_full_times.append(fight.fight_seconds)
	_meter_was_full = full


func _boss_hp() -> float:
	var total: float = 0.0
	for key: StringName in fight.spawned_actors():
		total += fight.fighter(key).combatant.health.hp
	return total


func _boss_max_hp() -> float:
	var total: float = 0.0
	for key: StringName in fight.spawned_actors():
		total += fight.fighter(key).combatant.health.max_hp
	return total


# --- Signals (bound methods, see AGENTS.md) ----------------------------------------

func _on_spawned(key: StringName, f: SimFighter) -> void:
	var actor: EncounterActorDef = definition.actor(key)
	var boss: BossDefinition = roster.get(actor.boss_id, null)
	if boss == null:
		return
	for special: SpecialDefinition in boss.specials:
		runner.register_special(f.id, special)


func _on_phase_changed(actor_key: StringName, boss_id: StringName, phase_index: int) -> void:
	_phase_times.append({"actor": String(actor_key), "boss": String(boss_id), "phase": phase_index, "at": _round(fight.fight_seconds)})


# No transition sequence is played here: the brain would wait for it.
func _on_transition_started(actor_key: StringName, _index: int, _sequence: CinematicSequence) -> void:
	fight.finish_transition(actor_key)


func _on_confirmed(attacker_id: StringName, _victim_id: StringName, _special: SpecialDefinition) -> void:
	if attacker_id == PLAYER_ID:
		_special_times.append(fight.fight_seconds)
	else:
		_boss_special_times.append(fight.fight_seconds)


func _on_burst(attacker_id: StringName, _victim_id: StringName, _hp: float) -> void:
	var side: String = "player" if attacker_id == PLAYER_ID else "boss"
	_bursts[side] = int(_bursts[side]) + 1


func _on_clash_ended(winner_id: StringName, _loser_id: StringName) -> void:
	_clashes += 1
	if winner_id == PLAYER_ID:
		_clash_wins += 1


func _on_meter_changed(_value: float, gained: float, _category: int, _tier: int) -> void:
	if gained > 0.0:
		_meter_gained += gained


# --- Report ------------------------------------------------------------------------

# Ends the fight (any special still running is aborted) and returns its report.
func finish() -> Dictionary:
	var result: Dictionary = _report()
	runner.abort()
	return result


func _report() -> Dictionary:
	var c: Combatant = player.combatant
	var seconds: float = fight.fight_seconds
	var outcome: String = String(OUTCOME_TIMEOUT)
	if fight.is_over():
		outcome = String(fight.outcome)
	var reasons: Array[String] = _partial_reasons()
	var max_hp: float = c.health.max_hp
	var boss_max: float = _boss_max_hp()
	var cost: float = _player_brain.moveset.special.opener.meter_cost
	var specials: Dictionary = {
		"player_landed": _special_times.size(),
		"boss_landed": _boss_special_times.size(),
		"player_bursts": int(_bursts["player"]),
		"boss_bursts": int(_bursts["boss"]),
		"clashes": _clashes,
		"clashes_won": _clash_wins,
		"player_times": _rounded(_special_times),
		"boss_times": _rounded(_boss_special_times),
	}
	var meter: Dictionary = {
		"gained_total": _round(_meter_gained),
		"gained_per_minute": _round(_meter_gained / maxf(seconds / 60.0, 0.001)),
		"special_cost": cost,
		"full_times": _rounded(_meter_full_times),
		"first_full_at": _round(_meter_full_times[0]) if not _meter_full_times.is_empty() else -1.0,
		"seconds_per_special": _round(_mean_gap(_special_times)),
	}
	return {
		"schema": SCHEMA_VERSION,
		"encounter": String(definition.encounter_id),
		"bosses": definition.boss_ids(),
		"boss_index": boss_index,
		"rank": rank if rank >= 0 else boss_index,
		"seed": run_seed,
		"outcome": outcome,
		"seconds": _round(seconds),
		"time_to_kill": _round(seconds) if outcome == "victory" else -1.0,
		"player_hp_max": _round(max_hp),
		"damage_taken": _round(_taken),
		"damage_taken_ratio": _round(_taken / maxf(max_hp, 0.001)),
		"healed": _round(_healed),
		"heals_used": _heals_at_start - c.heal_charges,
		"damage_dealt": _round(_dealt),
		"boss_hp_max": _round(boss_max),
		"boss_hp_left_ratio": _round(_boss_hp() / maxf(boss_max, 0.001)),
		"specials": specials,
		"meter": meter,
		"hits": _hits.duplicate(true),
		"hits_by_move": _rounded_moves(),
		"phases": _phase_times.duplicate(true),
		"parts_broken": _parts_broken,
		"partial": not reasons.is_empty(),
		"partial_reasons": reasons,
		"devices_ignored": definition.arena.devices.size() if definition.arena != null else 0,
	}


func _partial_reasons() -> Array[String]:
	var out: Array[String] = []
	for id: String in definition.boss_ids():
		var boss: BossDefinition = roster.get(StringName(id), null)
		if boss != null and boss.is_climbable():
			out.append("%s is climbable and the bot never climbs" % id)
	return out


func _rounded_moves() -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in _by_move.keys():
		var row: Dictionary = _by_move[key]
		out[str(key)] = {"hits": int(row["hits"]), "damage": _round(float(row["damage"]))}
	return out


func _rounded(list: Array[float]) -> Array[float]:
	var out: Array[float] = []
	for v: float in list:
		out.append(_round(v))
	return out


# The mean time between landed specials; the time to the first one when there
# is a single one, and -1 when there is none.
func _mean_gap(times: Array[float]) -> float:
	if times.is_empty():
		return -1.0
	if times.size() == 1:
		return times[0]
	return (times[times.size() - 1] - times[0]) / float(times.size() - 1)


func _round(value: float) -> float:
	return snappedf(value, 0.001)
