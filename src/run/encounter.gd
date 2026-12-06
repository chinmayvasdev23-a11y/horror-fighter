class_name Encounter
extends RefCounted
# One fight (S3.8, D-18, D-32, technical design §6.3): the player against the
# boss actors of an EncounterDefinition, from the intro to victory or defeat.
#
#   LOADING  before start();
#   INTRO    bosses hold, nobody can be hurt; the owner plays the sequence it
#            gets from intro_started and calls finish_intro();
#   FIGHT    step(dt) after every CombatSimulation.step(): who is down,
#            triggers on actor down, phase checkpoints, the end condition;
#   VICTORY, DEFEAT
#            everyone still standing stops; `ended` hands the outcome on.
#
# Actors spawn by role: those with spawn_at_start at once, the others through
# spawn_actor(). Every role except CAPTIVE gets a BossBrain; all share the
# attack tokens, the device states and the list of downed actors. Captives
# never count for ALL_DOWN; summons and adds count once they have arrived.
# The player's death beats a victory in the same step, and neither is declared
# while someone involved is still in a cinematic.
#
# Seeds: derive(run_seed, [encounter_id, attempt]), then per actor key, so a
# replayed attempt with the same inputs makes the same choices.
#
# Arena swaps (S3.9, D-18): the first MAIN actor's phases drive the arena.
# `arena_preload_wanted` comes when its HP drops to a STREAMED swap's
# preload_hp_pct, `arena_swap_started` when a new phase changes the arena (an
# in-place change at once; a streamed one after the phase's transition
# sequence). When the owner performs swaps (performs_arena_swaps), a streamed
# one holds the fight (in_transit: nobody can be hurt, bosses stand still, no
# time is counted) until finish_arena_swap() says where everyone arrives.
#
# This is simulation only. The owner steps it (EncounterNode in a scene),
# builds bodies through `spawner`, and listens to the signals for sequences,
# HUD, arena swaps and sound. Without a spawner the actors are kinematic
# sim fighters (headless fights and tests).

signal state_changed(from_state: State, to_state: State)
signal actor_spawned(actor_key: StringName, fighter: SimFighter)
# The owner plays `sequence`, then calls finish_intro().
signal intro_started(actor_key: StringName, sequence: CinematicSequence)
signal fight_started
signal phase_changed(actor_key: StringName, boss_id: StringName, phase_index: int)
# The owner plays `sequence`, then calls finish_transition(actor_key).
signal phase_transition_started(actor_key: StringName, phase_index: int, sequence: CinematicSequence)
signal actor_downed(actor_key: StringName)
signal device_state_changed(device_id: StringName, device_state: StringName)
# A device revealed itself (S3.15); every boss brain has been told.
signal device_revealed(device_id: StringName)
# A device effect for the presentation or the story layer: OPEN_PATH,
# LIGHTING and SEQUENCE (the owner plays effect.sequence). START_PHASE and
# DAMAGE_PART are applied here before this is emitted; every effect is.
signal device_effect(device_id: StringName, effect: DeviceEffectDef)
signal checkpoint_reached(snapshot: EncounterSnapshot)
# start() put a snapshot back: every fighter's transform is its saved one, so
# the owner of a scene body must move the body there.
signal restored(snapshot: EncounterSnapshot)
signal arena_preload_wanted(swap: ArenaSwapSpec)
# Phases from_index+1..to_index of the driving actor change the arena
# (arena_plan() is the result). `streamed` is null for a change in place.
signal arena_swap_started(from_index: int, to_index: int, streamed: ArenaSwapSpec)
# The fight goes on in the new arena: every fighter's transform is its new
# one, so the owner of a scene body must move the body there.
signal arena_swap_finished
signal ended(result: StringName)

enum State { LOADING, INTRO, FIGHT, VICTORY, DEFEAT }

const OUTCOME_VICTORY: StringName = &"victory"
const OUTCOME_DEFEAT: StringName = &"defeat"
const TEAM_BOSS: int = 1
# Longest wait for finish_intro() before the fight starts anyway.
const INTRO_TIMEOUT: float = 30.0
# Longest wait for finish_arena_swap() after a cutscene transit. A traversal
# is walked by the player, so it has no limit.
const CUTSCENE_TRANSIT_TIMEOUT: float = 60.0
const EPSILON: float = 0.0001

var definition: EncounterDefinition
var sim: CombatSimulation
var scaling: ScalingConfig
# Bosses already beaten this run (D-10).
var boss_index: int = 0
var run_seed: int = 0
var attempt: int = 0
var seed_value: int = 0
var tokens: AttackTokens
# Where the fight is set: spawn offsets are relative to it.
var anchor: Transform3D = Transform3D.IDENTITY
# spawner(actor: EncounterActorDef, boss: BossDefinition, where: Transform3D)
# -> SimFighter, already added to `sim`, with id = actor.actor_key.
var spawner: Callable = Callable()
var state: State = State.LOADING
var outcome: StringName = &""
# Time fought, without the intro and while the timer is not paused.
var fight_seconds: float = 0.0
# Set by the owner while a special's cinematic lock runs (S3.7).
var timer_paused: bool = false
# Set by an owner that carries out streamed arena swaps and calls
# finish_arena_swap(). Without one (headless fights) the fight never holds.
var performs_arena_swaps: bool = false
# True from a streamed swap's start until finish_arena_swap().
var in_transit: bool = false
# Shared with every brain (and with `devices`, which owns the states).
var device_states: Dictionary = {}
# The arena's devices (S3.15). The owner sets positions from the scene's
# device nodes and registers users with add_device_user().
var devices: ArenaDevices
var downed_actors: Array[StringName] = []
# The latest phase checkpoint, or null.
var checkpoint: EncounterSnapshot = null

# boss_id -> BossDefinition
var _bosses: Dictionary = {}
var _player: SimFighter = null
# actor_key -> SimFighter, spawned actors only.
var _fighters: Dictionary = {}
var _intro_time: float = 0.0
var _checkpoint_due: bool = false
# Phases of the driving actor whose arena change has not started; -1 = none.
var _swap_from: int = -1
var _swap_to: int = -1
var _preloads: Array[ArenaSwapSpec] = []
var _transit: ArenaSwapSpec = null
var _transit_time: float = 0.0


func _init(encounter: EncounterDefinition = null, bosses: Dictionary = {}, simulation: CombatSimulation = null, config: ScalingConfig = null, bosses_beaten: int = 0, seed_of_run: int = 0, attempt_number: int = 0) -> void:
	definition = encounter if encounter != null else EncounterDefinition.new()
	_bosses = bosses
	sim = simulation if simulation != null else CombatSimulation.new()
	scaling = config if config != null else ScalingConfig.new()
	boss_index = bosses_beaten
	run_seed = seed_of_run
	attempt = attempt_number
	seed_value = derive_seed(run_seed, definition.encounter_id, attempt)
	tokens = AttackTokens.new(definition.attack_tokens)
	devices = ArenaDevices.from_arena(definition.arena, device_states)
	devices.state_changed.connect(_on_device_state_changed)
	devices.revealed.connect(_on_device_revealed)
	devices.effect_fired.connect(_on_device_effect)


static func derive_seed(seed_of_run: int, encounter_id: StringName, attempt_number: int) -> int:
	return DeterministicRng.derive(seed_of_run, [String(encounter_id), attempt_number])


# HUD rows (S1.2): {"ids": Array[StringName], "name_keys": PackedStringArray,
# "shared_bars": PackedStringArray}. Mains first, then partners, then summons
# and adds; captives get no bar. Actors that have not arrived are listed too:
# the HUD shows their row once they are in the fight.
static func hud_rows(encounter: EncounterDefinition, bosses: Dictionary) -> Dictionary:
	var ids: Array[StringName] = []
	var keys: PackedStringArray = PackedStringArray()
	var bars: PackedStringArray = PackedStringArray()
	var order: Array = [[EncounterActorDef.Role.MAIN], [EncounterActorDef.Role.PARTNER], [EncounterActorDef.Role.SUMMON, EncounterActorDef.Role.ADD]]
	for roles: Array in order:
		for actor: EncounterActorDef in encounter.actors:
			if actor == null or not roles.has(actor.role):
				continue
			var boss: BossDefinition = bosses.get(actor.boss_id, null)
			ids.append(actor.actor_key)
			keys.append(boss.display_name_key if boss != null else "")
			bars.append(String(actor.shared_bar))
	return {"ids": ids, "name_keys": keys, "shared_bars": bars}


# Why start() would refuse this player, empty when it would not.
func check(player: SimFighter) -> PackedStringArray:
	var errors: PackedStringArray = PackedStringArray()
	DataValidation.check(errors, state == State.LOADING, "the encounter has already started")
	DataValidation.check(errors, player != null, "no player")
	DataValidation.check(errors, not definition.actors.is_empty(), "the encounter has no actors")
	for actor: EncounterActorDef in definition.actors:
		if actor == null:
			errors.append("an actor entry is empty")
			continue
		DataValidation.check(errors, _bosses.get(actor.boss_id, null) is BossDefinition, "no BossDefinition for %s" % actor.boss_id)
		DataValidation.check(errors, player == null or actor.actor_key != player.id, "actor_key %s is the player's id" % actor.actor_key)
	return errors


# Spawns the actors and begins: with the intro when a main actor has one, or
# straight into the fight. With a snapshot of this encounter (a checkpoint, or
# a saved fight) it restores that and skips the intro. Returns the problems
# that stopped it, empty when it started. The player must already be in `sim`;
# a player reused from a finished fight is freed of what that fight left on it.
func start(player: SimFighter, snapshot: EncounterSnapshot = null) -> PackedStringArray:
	var errors: PackedStringArray = check(player)
	if snapshot != null:
		DataValidation.check(errors, snapshot.encounter_id == definition.encounter_id, "the snapshot is of encounter %s" % snapshot.encounter_id)
	if not errors.is_empty():
		return errors
	_player = player
	# Cover stops attacks for as long as this fight's devices live.
	sim.cover_check = devices.cover_clear
	_release_player()
	if snapshot != null:
		_restore(snapshot)
		return errors
	var intro_actor: EncounterActorDef = _intro_actor()
	if intro_actor != null:
		_set_state(State.INTRO)
		_player.combatant.cinematic_invulnerable = true
	for actor: EncounterActorDef in definition.actors:
		if actor.spawn_at_start:
			_spawn(actor)
	if intro_actor != null:
		var boss: BossDefinition = _bosses[intro_actor.boss_id]
		intro_started.emit(intro_actor.actor_key, boss.intro_sequence)
	else:
		_begin_fight()
	return errors


func finish_intro() -> void:
	if state != State.INTRO:
		return
	_player.combatant.cinematic_invulnerable = false
	for key: Variant in _fighters.keys():
		var f: SimFighter = _fighters[key]
		f.combatant.cinematic_invulnerable = false
	_begin_fight()


func finish_transition(actor_key: StringName) -> void:
	var brain: BossBrain = brain_of(actor_key)
	if brain != null:
		brain.finish_transition()


# Brings in an actor that has not arrived yet (a summon, an add, a late
# partner). Null when the key is unknown, already here, or the fight is over.
func spawn_actor(actor_key: StringName) -> SimFighter:
	if state != State.INTRO and state != State.FIGHT:
		return null
	var actor: EncounterActorDef = definition.actor(actor_key)
	if actor == null or _fighters.has(actor_key):
		return null
	return _spawn(actor)


func fighter(actor_key: StringName) -> SimFighter:
	var f: SimFighter = _fighters.get(actor_key, null)
	return f


func brain_of(actor_key: StringName) -> BossBrain:
	var f: SimFighter = fighter(actor_key)
	return f.brain as BossBrain if f != null else null


func boss_of(actor_key: StringName) -> BossDefinition:
	var actor: EncounterActorDef = definition.actor(actor_key)
	if actor == null:
		return null
	var boss: BossDefinition = _bosses.get(actor.boss_id, null)
	return boss


# Keys of the actors in the fight, in definition order.
func spawned_actors() -> Array[StringName]:
	var out: Array[StringName] = []
	for actor: EncounterActorDef in definition.actors:
		if _fighters.has(actor.actor_key):
			out.append(actor.actor_key)
	return out


# The boss id the run and the meta systems know this fight by.
func main_boss_id() -> StringName:
	for actor: EncounterActorDef in definition.actors:
		if actor != null and actor.role == EncounterActorDef.Role.MAIN:
			return actor.boss_id
	return &""


# The first main actor's phase (SpecialRunner.phase_provider).
func main_phase() -> int:
	for actor: EncounterActorDef in definition.actors:
		if actor != null and actor.role == EncounterActorDef.Role.MAIN:
			var brain: BossBrain = brain_of(actor.actor_key)
			if brain != null:
				return brain.phase_index
	return 0


# The actor whose phases change the arena: the first MAIN one.
func arena_driver() -> StringName:
	for actor: EncounterActorDef in definition.actors:
		if actor != null and actor.role == EncounterActorDef.Role.MAIN:
			return actor.actor_key
	return &""


# The arena the fight is in now or, given a snapshot, the one it was taken in
# (the owner loads it before start()).
func arena_plan(snapshot: EncounterSnapshot = null) -> ArenaPlan:
	var key: StringName = arena_driver()
	var boss: BossDefinition = boss_of(key)
	var phase: int = 0
	var brain: BossBrain = brain_of(key)
	if snapshot != null:
		var entry: Dictionary = snapshot.actor_entry(key)
		phase = int(entry.get("phase", 0))
	elif brain != null:
		phase = brain.phase_index
	return ArenaPlan.at_phase(boss, phase, _run_tier_of(boss))


# Ends a streamed swap: the fight goes on with the player at `player_at` and
# the bosses at their spawn offsets from `new_anchor`.
func finish_arena_swap(player_at: Transform3D, new_anchor: Transform3D) -> void:
	if not in_transit:
		return
	in_transit = false
	_transit = null
	anchor = new_anchor
	_place(_player, player_at)
	_player.combatant.cinematic_invulnerable = false
	_player.combatant.in_cinematic = false
	for actor: EncounterActorDef in definition.actors:
		var f: SimFighter = fighter(actor.actor_key)
		if f == null:
			continue
		_place(f, _spawn_transform(actor.spawn_offset))
		f.combatant.cinematic_invulnerable = false
		f.combatant.in_cinematic = false
		var brain: BossBrain = f.brain as BossBrain
		if brain != null:
			brain.held = false
			brain.floor_height = anchor.origin.y
	arena_swap_finished.emit()


# Sets a device's state from outside a use (a sequence step, a script) and
# fires its effects. False for an unknown device or state.
func set_device_state(device_id: StringName, device_state: StringName) -> bool:
	return devices.set_state(device_id, device_state)


# A fighter that can work devices: its brain writes `intent` (PlayerBrain.device).
func add_device_user(fighter_id: StringName, intent: DeviceIntent) -> void:
	devices.add_user(fighter_id, intent)


func is_over() -> bool:
	return state == State.VICTORY or state == State.DEFEAT


# Call after every CombatSimulation.step(), with the same fixed dt.
func step(dt: float) -> void:
	if state == State.INTRO:
		_intro_time += dt
		if _intro_time >= INTRO_TIMEOUT - EPSILON:
			finish_intro()
		return
	if state != State.FIGHT:
		return
	if in_transit:
		_wait_for_arrival(dt)
		return
	if not timer_paused:
		fight_seconds += dt
	devices.step(sim)
	_check_downed()
	_update_arena()
	if in_transit:
		return
	# A checkpoint waits for a pending swap, so it is taken in the new arena.
	if _checkpoint_due and _swap_to < 0 and not _player.combatant.is_dead() and not _anyone_in_cinematic():
		_checkpoint_due = false
		checkpoint = take_snapshot()
		checkpoint_reached.emit(checkpoint)
	_check_end()


func take_snapshot() -> EncounterSnapshot:
	var s: EncounterSnapshot = EncounterSnapshot.new()
	s.encounter_id = definition.encounter_id
	s.run_seed = run_seed
	s.attempt = attempt
	s.boss_index = boss_index
	s.fight_seconds = fight_seconds
	if _player != null:
		s.player = EncounterSnapshot.fighter_state(_player)
	for actor: EncounterActorDef in definition.actors:
		var entry: Dictionary = {"key": String(actor.actor_key), "spawned": _fighters.has(actor.actor_key)}
		var f: SimFighter = fighter(actor.actor_key)
		if f != null:
			entry.merge(EncounterSnapshot.fighter_state(f))
			var brain: BossBrain = f.brain as BossBrain
			if brain != null:
				entry["phase"] = brain.phase_index
				entry["enrage_forced"] = brain.is_enrage_forced()
		s.actors.append(entry)
	for id: Variant in device_states.keys():
		s.devices[str(id)] = str(device_states[id])
	s.device_extra = devices.save_state()
	return s


# --- Spawning -----------------------------------------------------------------

func _spawn(actor: EncounterActorDef) -> SimFighter:
	var boss: BossDefinition = _bosses[actor.boss_id]
	var where: Transform3D = _spawn_transform(actor.spawn_offset)
	var f: SimFighter = null
	if spawner.is_valid():
		f = spawner.call(actor, boss, where)
	else:
		f = _spawn_kinematic(actor, boss, where)
	if f == null:
		push_error("Encounter %s: actor %s did not spawn" % [definition.encounter_id, actor.actor_key])
		return null
	var run_tier: int = RunScaling.apply_to_boss(f.combatant, boss, scaling, boss_index)
	_fighters[actor.actor_key] = f
	if actor.role != EncounterActorDef.Role.CAPTIVE:
		f.brain = _make_brain(actor, boss, run_tier)
	if state == State.INTRO:
		f.combatant.cinematic_invulnerable = true
	for down: StringName in downed_actors:
		_fire_triggers_on(actor.actor_key, down)
	actor_spawned.emit(actor.actor_key, f)
	return f


func _spawn_kinematic(actor: EncounterActorDef, boss: BossDefinition, where: Transform3D) -> SimFighter:
	var c: Combatant = Combatant.new(actor.actor_key, boss.stats, TEAM_BOSS)
	c.parts.setup(boss.parts)
	var f: SimFighter = SimFighter.new(actor.actor_key, TEAM_BOSS, c)
	f.hurt_defs = boss.hurt_capsules
	# As wide as the scene's body (S3.F3c): with the default 0.4 m a player
	# stood inside a giant's legs in the balance simulator.
	f.radius = boss.body_radius()
	f.xform = where
	f.xform_prev = where
	sim.add(f)
	return f


func _spawn_transform(offset: Vector3) -> Transform3D:
	var at: Vector3 = anchor * offset
	var look: Vector3 = _player.position() - at if _player != null else -anchor.basis.z
	look.y = 0.0
	if look.length_squared() < 0.000001:
		look = Vector3.FORWARD
	return Transform3D(Basis.looking_at(look.normalized(), Vector3.UP), at)


func _make_brain(actor: EncounterActorDef, boss: BossDefinition, run_tier: int) -> BossBrain:
	var rng: DeterministicRng = DeterministicRng.new(DeterministicRng.derive(seed_value, [String(actor.actor_key)]))
	var brain: BossBrain = BossBrain.new(boss, rng, run_tier)
	brain.target_id = _player.id
	brain.attack_tokens = tokens
	brain.device_states = device_states
	brain.device_positions = devices.positions
	brain.downed_actors = downed_actors
	brain.fairness.arena = definition.arena
	for id: StringName in devices.ids():
		if devices.is_revealed(id) and devices.def_of(id).hidden:
			brain.fairness.reveal(id)
	brain.floor_height = anchor.origin.y
	brain.phase_changed.connect(_on_phase_changed.bind(actor.actor_key))
	brain.phase_transition_started.connect(_on_transition_started.bind(actor.actor_key))
	if state != State.FIGHT:
		brain.hold_for_intro()
	return brain


func _intro_actor() -> EncounterActorDef:
	for actor: EncounterActorDef in definition.actors:
		if actor.role != EncounterActorDef.Role.MAIN or not actor.spawn_at_start:
			continue
		var boss: BossDefinition = _bosses[actor.boss_id]
		if boss.intro_sequence != null:
			return actor
	return null


func _begin_fight() -> void:
	_set_state(State.FIGHT)
	for key: Variant in _fighters.keys():
		var brain: BossBrain = brain_of(key)
		if brain != null:
			brain.begin_fight()
	fight_started.emit()


# --- Restoring ------------------------------------------------------------------

# A fight starts from neutral: no action, stun or protection carried over (the
# end of the last fight leaves the player protected).
func _release_player() -> void:
	var c: Combatant = _player.combatant
	c.stop_all()
	c.cinematic_invulnerable = false
	# A fight freed in the middle of an arena transit leaves this set.
	c.in_cinematic = false
	c.stun_remaining = 0.0
	c.buffer.end_stun()
	_player.velocity = Vector3.ZERO


func _restore(snapshot: EncounterSnapshot) -> void:
	fight_seconds = snapshot.fight_seconds
	for key: Variant in snapshot.devices.keys():
		var id: StringName = StringName(str(key))
		var saved: StringName = StringName(str(snapshot.devices[key]))
		var def: ArenaDeviceDef = devices.def_of(id)
		if def != null and def.states.has(String(saved)):
			device_states[id] = saved
	devices.load_state(snapshot.device_extra)
	EncounterSnapshot.apply_fighter_state(_player, snapshot.player)
	# The fight is on while spawning, so the brains are not held for an intro.
	_set_state(State.FIGHT)
	for actor: EncounterActorDef in definition.actors:
		var entry: Dictionary = snapshot.actor_entry(actor.actor_key)
		var arrived: bool = entry.get("spawned", actor.spawn_at_start)
		if not arrived:
			continue
		var f: SimFighter = _spawn(actor)
		if f == null or not entry.has("hp"):
			continue
		EncounterSnapshot.apply_fighter_state(f, entry)
		var brain: BossBrain = f.brain as BossBrain
		if brain != null:
			var phase: int = int(entry.get("phase", 0))
			brain.restore_phase(phase)
			if bool(entry.get("enrage_forced", false)):
				brain.enrage_now()
		if f.combatant.is_dead():
			downed_actors.append(actor.actor_key)
	for down: StringName in downed_actors:
		_fire_triggers(down)
	checkpoint = snapshot
	restored.emit(snapshot)
	fight_started.emit()


# --- Arena swaps ----------------------------------------------------------------

func _run_tier_of(boss: BossDefinition) -> int:
	if boss != null and boss.override_fixed_tier >= 0:
		return boss.override_fixed_tier
	var multipliers: Dictionary = RunScaling.boss_multipliers(scaling, boss_index)
	return int(multipliers["tier"])


func _update_arena() -> void:
	var key: StringName = arena_driver()
	var brain: BossBrain = brain_of(key)
	if brain == null:
		return
	var f: SimFighter = fighter(key)
	if f.combatant.is_dead() or _player.combatant.is_dead():
		_swap_from = -1
		_swap_to = -1
		return
	_want_preloads(brain, f)
	if _swap_to < 0 or _anyone_in_cinematic():
		return
	var streamed: ArenaSwapSpec = ArenaPlan.streamed_between(brain.definition, _swap_from, _swap_to, brain.tier)
	# A change in place happens during the phase's transition sequence; moving
	# to another scene waits for that sequence to end.
	if streamed != null and brain.is_awaiting_transition():
		return
	var from_index: int = _swap_from
	var to_index: int = _swap_to
	_swap_from = -1
	_swap_to = -1
	if ArenaPlan.swaps_between(brain.definition, from_index, to_index, brain.tier).is_empty():
		return
	if streamed != null and performs_arena_swaps:
		_begin_transit(streamed)
	arena_swap_started.emit(from_index, to_index, streamed)


func _want_preloads(brain: BossBrain, f: SimFighter) -> void:
	var ratio: float = f.combatant.health.ratio()
	# From the arena the fight is still in: one big hit can enter the phase
	# in the same step as it crosses the preload threshold.
	var shown: int = _swap_from if _swap_to >= 0 else brain.phase_index
	for i: int in range(shown + 1, brain.definition.phases.size()):
		var swap: ArenaSwapSpec = ArenaPlan.swap_of(brain.definition, i, brain.tier)
		if swap == null or swap.kind != ArenaSwapSpec.Kind.STREAMED or _preloads.has(swap):
			continue
		if ratio <= swap.preload_hp_pct + EPSILON:
			_preloads.append(swap)
			arena_preload_wanted.emit(swap)


# Holds the fight while the owner takes it to another scene. The bosses are
# in the cutscene; the player is too, unless they walk there (a traversal).
func _begin_transit(swap: ArenaSwapSpec) -> void:
	in_transit = true
	_transit = swap
	_transit_time = 0.0
	tokens.clear()
	devices.end_all_uses()
	var held_player: bool = swap.transit == ArenaSwapSpec.Transit.CUTSCENE
	_hold_fighter(_player, held_player)
	for key: StringName in spawned_actors():
		var f: SimFighter = fighter(key)
		_hold_fighter(f, true)
		var brain: BossBrain = f.brain as BossBrain
		if brain != null:
			brain.held = true


func _hold_fighter(f: SimFighter, in_cutscene: bool) -> void:
	if f.combatant.is_dead():
		return
	f.combatant.stop_all()
	f.combatant.cinematic_invulnerable = true
	f.combatant.in_cinematic = in_cutscene
	f.velocity = Vector3.ZERO
	f.knockback_velocity = Vector3.ZERO


func _place(f: SimFighter, where: Transform3D) -> void:
	f.xform = where
	f.xform_prev = where
	f.velocity = Vector3.ZERO
	f.knockback_velocity = Vector3.ZERO


func _wait_for_arrival(dt: float) -> void:
	if _transit.transit != ArenaSwapSpec.Transit.CUTSCENE:
		return
	_transit_time += dt
	if _transit_time >= CUTSCENE_TRANSIT_TIMEOUT - EPSILON:
		finish_arena_swap(_player.xform, anchor)


# --- Downed actors, triggers, end -----------------------------------------------

func _check_downed() -> void:
	for actor: EncounterActorDef in definition.actors:
		var f: SimFighter = fighter(actor.actor_key)
		if f == null or downed_actors.has(actor.actor_key) or not f.combatant.is_dead():
			continue
		downed_actors.append(actor.actor_key)
		tokens.release_token(f.id)
		actor_downed.emit(actor.actor_key)
		_fire_triggers(actor.actor_key)


func _fire_triggers(down_key: StringName) -> void:
	for key: StringName in spawned_actors():
		_fire_triggers_on(key, down_key)


func _fire_triggers_on(actor_key: StringName, down_key: StringName) -> void:
	var brain: BossBrain = brain_of(actor_key)
	if brain == null or downed_actors.has(actor_key):
		return
	for t: EncounterTrigger in definition.triggers:
		if t == null or not t.fired_by(down_key) or not t.applies_to(actor_key, down_key):
			continue
		if t.phase_index >= 0:
			brain.request_phase(t.phase_index)
		if t.enrage:
			brain.enrage_now()


func _check_end() -> void:
	var lost: bool = _player.combatant.is_dead()
	if not lost and not _won():
		return
	if _anyone_in_cinematic():
		return
	_end(OUTCOME_DEFEAT if lost else OUTCOME_VICTORY)


func _won() -> bool:
	match definition.end_condition:
		EncounterDefinition.EndCondition.MAIN_DOWN:
			return _all_down([EncounterActorDef.Role.MAIN])
		EncounterDefinition.EndCondition.ALL_DOWN:
			if not _all_down([EncounterActorDef.Role.MAIN, EncounterActorDef.Role.PARTNER]):
				return false
			for actor: EncounterActorDef in definition.actors:
				if actor.role != EncounterActorDef.Role.SUMMON and actor.role != EncounterActorDef.Role.ADD:
					continue
				if _fighters.has(actor.actor_key) and not downed_actors.has(actor.actor_key):
					return false
			return true
		EncounterDefinition.EndCondition.ACTOR_DOWN:
			return downed_actors.has(definition.end_actor_key)
		EncounterDefinition.EndCondition.DEVICE_STATE:
			var current: StringName = device_states.get(definition.end_device_id, &"")
			return current == definition.end_device_state
		EncounterDefinition.EndCondition.SURVIVE_SECONDS:
			return fight_seconds >= definition.end_seconds - EPSILON
	return false


func _all_down(roles: Array) -> bool:
	for actor: EncounterActorDef in definition.actors:
		if roles.has(actor.role) and not downed_actors.has(actor.actor_key):
			return false
	return true


func _anyone_in_cinematic() -> bool:
	if _player.combatant.in_cinematic:
		return true
	for key: Variant in _fighters.keys():
		var f: SimFighter = _fighters[key]
		if f.combatant.in_cinematic:
			return true
	return false


func _end(result: StringName) -> void:
	outcome = result
	devices.end_all_uses()
	_checkpoint_due = false
	_swap_from = -1
	_swap_to = -1
	var standing: Array[SimFighter] = [_player]
	for key: StringName in spawned_actors():
		standing.append(fighter(key))
	for f: SimFighter in standing:
		var brain: BossBrain = f.brain as BossBrain
		if brain != null:
			brain.stand_down()
		if f.combatant.is_dead():
			continue
		f.combatant.stop_all()
		# Nothing still in flight may change the outcome.
		f.combatant.cinematic_invulnerable = true
		f.velocity = Vector3.ZERO
	tokens.clear()
	_set_state(State.VICTORY if result == OUTCOME_VICTORY else State.DEFEAT)
	ended.emit(result)


# --- Brain signals ---------------------------------------------------------------

func _on_phase_changed(from_index: int, to_index: int, actor_key: StringName) -> void:
	var actor: EncounterActorDef = definition.actor(actor_key)
	phase_changed.emit(actor_key, actor.boss_id, to_index)
	# Emitted inside the combat step: the arena changes in step().
	if actor_key == arena_driver():
		if _swap_to < 0:
			_swap_from = from_index
		_swap_to = to_index
	if actor.role != EncounterActorDef.Role.MAIN:
		return
	# Emitted inside the combat step: the snapshot is taken in step(). A new
	# phase is a checkpoint unless its arena swap says otherwise (D-18).
	var boss: BossDefinition = _bosses[actor.boss_id]
	var swap: ArenaSwapSpec = boss.phases[to_index].arena_transition
	if swap == null or swap.checkpoint:
		_checkpoint_due = true


func _on_transition_started(index: int, sequence: CinematicSequence, actor_key: StringName) -> void:
	phase_transition_started.emit(actor_key, index, sequence)


func _set_state(next: State) -> void:
	if next == state:
		return
	var previous: State = state
	state = next
	state_changed.emit(previous, next)


# --- Devices ---------------------------------------------------------------------

func _on_device_state_changed(device_id: StringName, device_state: StringName) -> void:
	device_state_changed.emit(device_id, device_state)


func _on_device_revealed(device_id: StringName) -> void:
	for key: StringName in spawned_actors():
		var brain: BossBrain = brain_of(key)
		if brain != null:
			brain.fairness.reveal(device_id)
	device_revealed.emit(device_id)


# START_PHASE asks a boss for a phase: the actor named by effect.target, else
# the actors of the device's owner boss, else the main actors. DAMAGE_PART
# damages effect.target on the owner boss's actors, or on every boss that has
# that part when the device belongs to the arena.
func _on_device_effect(device_id: StringName, effect: DeviceEffectDef) -> void:
	var def: ArenaDeviceDef = devices.def_of(device_id)
	var owner_boss: StringName = def.owner_boss_id if def != null else &""
	match effect.kind:
		DeviceEffectDef.Kind.START_PHASE:
			for key: StringName in _effect_actors(effect.target, owner_boss, true):
				var brain: BossBrain = brain_of(key)
				if brain != null and not downed_actors.has(key):
					brain.request_phase(effect.phase_index)
		DeviceEffectDef.Kind.DAMAGE_PART:
			for key: StringName in _effect_actors(&"", owner_boss, false):
				var f: SimFighter = fighter(key)
				if f != null and f.combatant.parts.has_part(effect.target):
					f.combatant.parts.damage(effect.target, effect.amount)
		_:
			pass
	device_effect.emit(device_id, effect)


func _effect_actors(actor_key: StringName, owner_boss: StringName, mains_by_default: bool) -> Array[StringName]:
	var out: Array[StringName] = []
	for actor: EncounterActorDef in definition.actors:
		if not _fighters.has(actor.actor_key):
			continue
		var pick: bool = false
		if actor_key != &"":
			pick = actor.actor_key == actor_key
		elif owner_boss != &"":
			pick = actor.boss_id == owner_boss
		else:
			pick = actor.role == EncounterActorDef.Role.MAIN or not mains_by_default
		if pick:
			out.append(actor.actor_key)
	return out
