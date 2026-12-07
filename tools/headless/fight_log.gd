class_name FightLog
extends RefCounted
# What happened in one fight, for the bot playtests (S3.16): the numbers the
# reviewer reads in tests/output/fights/<boss_id>.json, the key moments the
# capture scenarios take a frame at, and the rule breaks seen while the fight
# ran. It watches a CombatSimulation, an Encounter and (optionally) a
# SpecialRunner and never changes them, so it works on the bodiless fights of
# BalanceFight and on the scene fights of tools/ci/capture.gd alike.
#
# Call step(dt) once per 60 Hz tick, after the simulation, the runner and the
# encounter have stepped. dt is game time (hit-stop does not change it).
#
# Rule breaks (D-17), counted per kind and move:
#   - no_telegraph: a boss attack with active windows and no TelegraphCue;
#   - short_telegraph: the first active frame came before MIN_SWING seconds
#     (0.12 s, the visible forward swing of D-17) of the action had played;
#   - hit_without_windup: a boss hit made contact in a run with a short
#     telegraph, i.e. a hit the player had no visible wind-up for;
#   - stuck: a fighter that can act sat still with nothing running for over
#     STUCK_SECONDS while the fight was on.
# `validate()` keeps the first two out of the data; this checks what actually
# played, including chained and branched moves.

signal event_raised(kind: StringName, label: String)

const SCHEMA_VERSION: int = 1
const MIN_SWING: float = 0.12
const STUCK_SECONDS: float = 3.0
# A fighter that moves farther than this from where it started waiting is not
# stuck (metres).
const STUCK_MOVE: float = 0.1
const KIND_TELEGRAPH: StringName = &"telegraph"
const KIND_SPECIAL: StringName = &"special"
const KIND_PHASE: StringName = &"phase"
const KIND_PART: StringName = &"part_broken"
const KIND_DEATH: StringName = &"death"
const BREAK_NO_TELEGRAPH: StringName = &"no_telegraph"
const BREAK_SHORT_TELEGRAPH: StringName = &"short_telegraph"
const BREAK_HIT_NO_WINDUP: StringName = &"hit_without_windup"
const BREAK_STUCK: StringName = &"stuck"

var boss_id: StringName = &""
var player_id: StringName = &"player"

var sim: CombatSimulation
var encounter: Encounter
var runner: SpecialRunner

# Game seconds since the first step().
var clock: float = 0.0

var _taken: float = 0.0
var _healed: float = 0.0
var _dealt: float = 0.0
var _last_hp: float = -1.0
var _last_boss_hp: float = -1.0
var _boss_hp_max: float = 0.0
var _player_hp_max: float = 0.0
var _hits: Dictionary = {"player": {}, "boss": {}}
var _boss_moves: Dictionary = {}
var _player_moves: Dictionary = {}
var _specials: Dictionary = {"player_landed": 0, "boss_landed": 0, "player_bursts": 0, "boss_bursts": 0}
var _phases: Array = []
var _parts_broken: int = 0
var _events: Array = []
var _breaks: Dictionary = {}
var _runs: Dictionary = {}
var _queue: Array[HitResult] = []
var _waiting: Dictionary = {}
var _death_seen: Dictionary = {}
var _ended_at: float = -1.0
var _outcome: StringName = &""


func _init(simulation: CombatSimulation, fight: Encounter, special_runner: SpecialRunner, player_fighter_id: StringName = &"player", id: StringName = &"") -> void:
	sim = simulation
	encounter = fight
	runner = special_runner
	player_id = player_fighter_id
	boss_id = id if id != &"" else fight.main_boss_id()
	_hits = {"player": _empty_hits(), "boss": _empty_hits()}
	sim.hit_resolved.connect(_on_hit)
	encounter.phase_changed.connect(_on_phase_changed)
	encounter.ended.connect(_on_ended)
	if runner != null:
		runner.confirmed.connect(_on_confirmed)
		runner.burst_landed.connect(_on_burst)


# Lets go of the signals, for a log that outlives the fight it watched.
func detach() -> void:
	if sim != null and sim.hit_resolved.is_connected(_on_hit):
		sim.hit_resolved.disconnect(_on_hit)
	if encounter != null:
		if encounter.phase_changed.is_connected(_on_phase_changed):
			encounter.phase_changed.disconnect(_on_phase_changed)
		if encounter.ended.is_connected(_on_ended):
			encounter.ended.disconnect(_on_ended)
	if runner != null:
		if runner.confirmed.is_connected(_on_confirmed):
			runner.confirmed.disconnect(_on_confirmed)
		if runner.burst_landed.is_connected(_on_burst):
			runner.burst_landed.disconnect(_on_burst)


# One tick, after the simulation and the encounter stepped.
func step(dt: float) -> void:
	clock += dt
	_watch_runs()
	_drain_hits()
	_sample_hp()
	_watch_stuck(dt)
	_watch_deaths()


func is_over() -> bool:
	return encounter.is_over()


# --- Signals (bound methods, see AGENTS.md) ----------------------------------------

func _on_hit(result: HitResult) -> void:
	_queue.append(result)


func _on_phase_changed(actor_key: StringName, boss: StringName, phase_index: int) -> void:
	_phases.append({"actor": String(actor_key), "boss": String(boss), "phase": phase_index, "at": _round(clock)})
	_raise(KIND_PHASE, "%s_phase_%d" % [actor_key, phase_index])


func _on_ended(result: StringName) -> void:
	_outcome = result
	_ended_at = clock


func _on_confirmed(attacker_id: StringName, _victim_id: StringName, special: SpecialDefinition) -> void:
	var side: String = "player" if attacker_id == player_id else "boss"
	_specials[side + "_landed"] = int(_specials[side + "_landed"]) + 1
	_raise(KIND_SPECIAL, "%s_%s" % [attacker_id, special.opener.action_id if special != null and special.opener != null else "special"])


func _on_burst(attacker_id: StringName, _victim_id: StringName, _hp: float) -> void:
	var side: String = "player" if attacker_id == player_id else "boss"
	_specials[side + "_bursts"] = int(_specials[side + "_bursts"]) + 1


# --- Watching ----------------------------------------------------------------------

# Boss-side attacks: a new run of an executor is a telegraph starting; its first
# active frame must come after the minimum swing.
func _watch_runs() -> void:
	for f: SimFighter in sim.fighters:
		if f.team == 0:
			continue
		var index: int = 0
		for ex: ActionExecutor in f.combatant.all_executors():
			index += 1
			if not ex.is_running():
				continue
			var key: String = "%s:%d" % [f.id, index]
			var run: Dictionary = _runs.get(key, {})
			if run.is_empty() or int(run["serial"]) != ex.run_serial:
				run = {"serial": ex.run_serial, "action": String(ex.current_id()), "start": clock - ex.time, "first_active": -1.0, "short": false}
				_runs[key] = run
				if ex.action.has_active_windows() and ex.action.payload != null:
					_raise(KIND_TELEGRAPH, "%s_%s" % [f.id, ex.current_id()])
					if ex.action.telegraph == null:
						_break(BREAK_NO_TELEGRAPH, String(ex.current_id()), "%s has active windows and no telegraph" % ex.current_id())
			if float(run["first_active"]) < 0.0 and ex.state.phase == ActionState.Phase.ACTIVE:
				var swing: float = ex.time
				run["first_active"] = swing
				if swing < MIN_SWING - 0.0001:
					run["short"] = true
					_break(BREAK_SHORT_TELEGRAPH, String(ex.current_id()), "%s: first active frame after %.3f s, under the %.2f s swing" % [ex.current_id(), swing, MIN_SWING])


func _drain_hits() -> void:
	for r: HitResult in _queue:
		_count(r)
	_queue.clear()


func _count(r: HitResult) -> void:
	var attacker: SimFighter = sim.get_fighter(r.attacker_id)
	if attacker == null:
		return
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
		_raise(KIND_PART, "%s_%s" % [r.defender_id, r.part_id])
	if r.landed():
		var moves: Dictionary = _boss_moves if side == "boss" else _player_moves
		var row: Dictionary = moves.get(String(r.action_id), {"hits": 0, "damage": 0.0})
		row["hits"] = int(row["hits"]) + 1
		row["damage"] = float(row["damage"]) + r.hp_damage
		moves[String(r.action_id)] = row
	if side == "boss" and r.outcome != HitResult.Outcome.IGNORED and not r.from_device:
		var run: Dictionary = _run_of(r.attacker_id, r.action_id)
		if not run.is_empty() and bool(run["short"]):
			_break(BREAK_HIT_NO_WINDUP, String(r.action_id), "%s hit after a first active frame under %.2f s" % [r.action_id, MIN_SWING])


func _run_of(fighter_id: StringName, action_id: StringName) -> Dictionary:
	var prefix: String = "%s:" % fighter_id
	for key: Variant in _runs.keys():
		var run: Dictionary = _runs[key]
		if str(key).begins_with(prefix) and run["action"] == String(action_id):
			return run
	return {}


# Player HP lost and regained and boss HP lost, once per tick (HP changed by a
# special's sequence is included, which counting hits would miss).
func _sample_hp() -> void:
	var player: SimFighter = sim.get_fighter(player_id)
	if player != null:
		var hp: float = player.combatant.health.hp
		_player_hp_max = player.combatant.health.max_hp
		if _last_hp >= 0.0:
			if hp < _last_hp:
				_taken += _last_hp - hp
			elif hp > _last_hp:
				_healed += hp - _last_hp
		_last_hp = hp
	var boss_hp: float = 0.0
	var boss_max: float = 0.0
	for key: StringName in encounter.spawned_actors():
		var f: SimFighter = encounter.fighter(key)
		boss_hp += f.combatant.health.hp
		boss_max += f.combatant.health.max_hp
	_boss_hp_max = boss_max
	if _last_boss_hp >= 0.0 and boss_hp < _last_boss_hp:
		_dealt += _last_boss_hp - boss_hp
	_last_boss_hp = boss_hp


# A fighter that can act, with nothing running and no movement, for too long
# while the fight is on. A cinematic lock or a stagger starts the count again.
func _watch_stuck(dt: float) -> void:
	var on: bool = encounter.state == Encounter.State.FIGHT
	for f: SimFighter in sim.fighters:
		var c: Combatant = f.combatant
		var busy: bool = not on or c.is_dead() or c.in_cinematic or not c.can_act() or f.climbing or f.clinging
		if not busy:
			for ex: ActionExecutor in c.all_executors():
				if ex.is_running():
					busy = true
		var w: Dictionary = _waiting.get(String(f.id), {})
		var at: Vector3 = w.get("at", Vector3.ZERO)
		if busy or w.is_empty() or f.position().distance_to(at) > STUCK_MOVE:
			_waiting[String(f.id)] = {"since": 0.0, "at": f.position(), "reported": false}
			continue
		var since: float = float(w["since"]) + dt
		w["since"] = since
		if since >= STUCK_SECONDS and not bool(w["reported"]):
			w["reported"] = true
			_break(BREAK_STUCK, String(f.id), "%s idle for %.1f s at (%.1f, %.1f, %.1f)" % [f.id, since, at.x, at.y, at.z])


func _watch_deaths() -> void:
	for f: SimFighter in sim.fighters:
		if f.combatant.is_dead() and not _death_seen.has(String(f.id)):
			_death_seen[String(f.id)] = clock
			_raise(KIND_DEATH, String(f.id))


# --- Output ------------------------------------------------------------------------

func _raise(kind: StringName, label: String) -> void:
	_events.append({"at": _round(clock), "kind": String(kind), "label": label})
	event_raised.emit(kind, label)


func _break(kind: StringName, subject: String, detail: String) -> void:
	var key: String = "%s:%s" % [kind, subject]
	var row: Dictionary = _breaks.get(key, {})
	if row.is_empty():
		row = {"kind": String(kind), "subject": subject, "detail": detail, "first_at": _round(clock), "count": 0}
		_breaks[key] = row
	row["count"] = int(row["count"]) + 1


func rule_break_count() -> int:
	var total: int = 0
	for key: Variant in _breaks.keys():
		var row: Dictionary = _breaks[key]
		total += int(row["count"])
	return total


func _empty_hits() -> Dictionary:
	return {"landed": 0, "deflected": 0, "guarded": 0, "evaded": 0, "armoured": 0, "posture_broken": 0}


# The report of the fight so far (a Dictionary that survives JSON.stringify).
# `extra` is merged in (the capture scenario adds its frame counts).
func report(extra: Dictionary = {}) -> Dictionary:
	var outcome: String = String(_outcome) if encounter.is_over() else "timeout"
	var fight_seconds: float = encounter.fight_seconds
	var out: Dictionary = {
		"schema": SCHEMA_VERSION,
		"boss_id": String(boss_id),
		"encounter": String(encounter.definition.encounter_id),
		"outcome": outcome,
		"seconds": _round(clock),
		"fight_seconds": _round(fight_seconds),
		"time_to_kill": _round(fight_seconds) if outcome == String(Encounter.OUTCOME_VICTORY) else -1.0,
		"player_hp_max": _round(_player_hp_max),
		"damage_taken": _round(_taken),
		"damage_taken_ratio": _round(_taken / maxf(_player_hp_max, 0.001)),
		"healed": _round(_healed),
		"damage_dealt": _round(_dealt),
		"boss_hp_max": _round(_boss_hp_max),
		"boss_hp_left_ratio": _round(maxf(_last_boss_hp, 0.0) / maxf(_boss_hp_max, 0.001)),
		"specials": _specials.duplicate(),
		"phases": _phases.duplicate(true),
		"hits": _hits.duplicate(true),
		"hits_by_move": _rounded_moves(_boss_moves),
		"player_hits_by_move": _rounded_moves(_player_moves),
		"parts_broken": _parts_broken,
		"rule_breaks": _breaks.values().duplicate(true),
		"events": _events.duplicate(true),
	}
	out.merge(extra, true)
	return out


func _rounded_moves(moves: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in moves.keys():
		var row: Dictionary = moves[key]
		out[str(key)] = {"hits": int(row["hits"]), "damage": _round(float(row["damage"]))}
	return out


func _round(value: float) -> float:
	return snappedf(value, 0.001)
