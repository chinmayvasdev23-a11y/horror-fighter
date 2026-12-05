extends TestCase
# Encounter flow (S3.8) in the headless simulation: spawning by role, the
# intro, attack tokens, actors going down and their triggers, end conditions,
# phase checkpoints, snapshots and retries.

const TICK: float = 1.0 / 60.0
const RUN_SEED: int = 4242

var sim: CombatSimulation
var player: SimFighter
var fight: Encounter
var outcomes: Array[StringName] = []
var downed: Array[StringName] = []
var started: Array[String] = []


func before_each() -> void:
	outcomes = []
	downed = []
	started = []


# --- Builders ------------------------------------------------------------------

func move(action: ActionDefinition) -> BossMoveEntry:
	var e: BossMoveEntry = BossMoveEntry.new()
	e.action = action
	e.min_distance = 0.0
	e.max_distance = 6.0
	e.max_angle_deg = 90.0
	e.max_consecutive = 3
	return e


# One phase per threshold, each with the sweep alone.
func boss(id: StringName, thresholds: Array = [1.0]) -> BossDefinition:
	var d: BossDefinition = BossDefinition.new()
	d.boss_id = id
	d.display_name_key = String(id).to_upper()
	d.height = 2.4
	d.scale_tier = BossDefinition.ScaleTier.S
	d.stats = PlaceholderMoves.dummy_stats()
	d.hurt_capsules = PlaceholderMoves.dummy_hurt_capsules()
	var lock_point: LockOnSocket = LockOnSocket.new()
	lock_point.socket = &"torso"
	d.lock_on_sockets = [lock_point]
	var phases: Array[BossPhaseDefinition] = []
	for i: int in thresholds.size():
		var p: BossPhaseDefinition = BossPhaseDefinition.new()
		p.phase_index = i
		p.entry_hp_pct = thresholds[i]
		p.idle_gap_min = 0.4
		p.idle_gap_max = 0.8
		p.move_pool = [move(PlaceholderMoves.dummy_sweep())]
		phases.append(p)
	d.phases = phases
	return d


func actor(key: StringName, boss_id: StringName, role: EncounterActorDef.Role = EncounterActorDef.Role.MAIN, offset: Vector3 = Vector3.ZERO, at_start: bool = true) -> EncounterActorDef:
	var a: EncounterActorDef = EncounterActorDef.new()
	a.actor_key = key
	a.boss_id = boss_id
	a.role = role
	a.spawn_offset = offset
	a.spawn_at_start = at_start
	return a


func encounter(actors: Array, condition: EncounterDefinition.EndCondition = EncounterDefinition.EndCondition.MAIN_DOWN) -> EncounterDefinition:
	var d: EncounterDefinition = EncounterDefinition.new()
	d.encounter_id = &"test_fight"
	var list: Array[EncounterActorDef] = []
	list.assign(actors)
	d.actors = list
	d.end_condition = condition
	return d


func trio(tokens: int = 1) -> EncounterDefinition:
	var actors: Array = []
	var offsets: Array[Vector3] = [Vector3(-2.5, 0.0, 0.0), Vector3(0.0, 0.0, -0.5), Vector3(2.5, 0.0, 0.0)]
	for i: int in 3:
		var a: EncounterActorDef = actor(StringName("sister_%d" % i), &"sister", EncounterActorDef.Role.MAIN, offsets[i])
		a.shared_bar = &"sisters"
		actors.append(a)
	var d: EncounterDefinition = encounter(actors, EncounterDefinition.EndCondition.ALL_DOWN)
	d.attack_tokens = tokens
	return d


func summoner() -> EncounterDefinition:
	var d: EncounterDefinition = encounter([
		actor(&"summoner", &"witch"),
		actor(&"imp_1", &"imp", EncounterActorDef.Role.SUMMON, Vector3(2.0, 0.0, 0.0)),
		actor(&"imp_2", &"imp", EncounterActorDef.Role.SUMMON, Vector3(-2.0, 0.0, 0.0), false),
	], EncounterDefinition.EndCondition.ACTOR_DOWN)
	d.end_actor_key = &"summoner"
	return d


func bosses() -> Dictionary:
	return {&"sister": boss(&"sister"), &"witch": boss(&"witch", [1.0, 0.5]), &"imp": boss(&"imp")}


# A fresh simulation with a player 3 m south of the anchor who survives the
# whole test, and an encounter in it that has not started.
func build(definition: EncounterDefinition, roster: Dictionary = {}, seed_of_run: int = RUN_SEED, attempt: int = 0, boss_index: int = 0) -> Encounter:
	sim = CombatSimulation.new()
	var stats: CombatantStats = PlaceholderMoves.player_stats()
	stats.max_hp = 100000.0
	player = SimFighter.new(&"player", 0, Combatant.new(&"player", stats, 0))
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.set_position(Vector3(0.0, 0.0, 3.0))
	player.xform_prev = player.xform
	sim.add(player)
	var used: Dictionary = roster if not roster.is_empty() else bosses()
	fight = Encounter.new(definition, used, sim, ScalingConfig.new(), boss_index, seed_of_run, attempt)
	fight.ended.connect(_on_ended)
	fight.actor_downed.connect(_on_downed)
	fight.actor_spawned.connect(_on_spawned)
	return fight


func begin(definition: EncounterDefinition, roster: Dictionary = {}) -> Encounter:
	build(definition, roster)
	assert_empty(fight.start(player))
	return fight


func _on_ended(result: StringName) -> void:
	outcomes.append(result)


func _on_downed(key: StringName) -> void:
	downed.append(key)


func _on_spawned(key: StringName, f: SimFighter) -> void:
	f.combatant.executor.started.connect(_on_action.bind(key))


func _on_action(action: ActionDefinition, key: StringName) -> void:
	started.append("%s:%s" % [key, action.action_id])


func run(ticks: int) -> void:
	for i: int in ticks:
		sim.step(TICK)
		fight.step(TICK)


func kill(key: StringName) -> void:
	var c: Combatant = fight.fighter(key).combatant
	c.health.damage(c.health.max_hp)


func attacking() -> int:
	var count: int = 0
	for key: StringName in fight.spawned_actors():
		if fight.fighter(key).combatant.executor.is_running():
			count += 1
	return count


# --- Tokens -----------------------------------------------------------------------

func test_attack_tokens() -> void:
	var tokens: AttackTokens = AttackTokens.new(2)
	assert_true(tokens.request_token(&"a"))
	assert_true(tokens.request_token(&"a"), "asking again is free")
	assert_true(tokens.request_token(&"b"))
	assert_false(tokens.request_token(&"c"))
	tokens.release_token(&"a")
	assert_false(tokens.has_token(&"a"))
	assert_true(tokens.request_token(&"c"))
	assert_eq(tokens.holders(), [&"b", &"c"] as Array[StringName])
	tokens.clear()
	assert_empty(tokens.holders())
	assert_eq(AttackTokens.new(0).capacity, 1)


# --- Starting -------------------------------------------------------------------------

func test_actors_spawn_by_role_and_are_scaled() -> void:
	var d: EncounterDefinition = summoner()
	d.actors.append(actor(&"captive", &"imp", EncounterActorDef.Role.CAPTIVE, Vector3(0.0, 0.0, -4.0)))
	build(d, {}, RUN_SEED, 0, 4)
	assert_empty(fight.start(player))
	assert_eq(fight.state, Encounter.State.FIGHT, "no intro sequence: straight in")
	assert_eq(fight.spawned_actors(), [&"summoner", &"imp_1", &"captive"] as Array[StringName])
	assert_null(fight.fighter(&"imp_2"))
	assert_not_null(fight.brain_of(&"summoner"))
	assert_null(fight.brain_of(&"captive"), "a captive does not fight")
	assert_almost(fight.fighter(&"summoner").combatant.health.max_hp, 600.0 * 1.24, 0.001)
	assert_eq(fight.brain_of(&"summoner").tier, 1)
	assert_eq(fight.brain_of(&"summoner").target_id, &"player")
	assert_vec_almost(fight.fighter(&"imp_1").position(), Vector3(2.0, 0.0, 0.0), 0.001)
	assert_gt(fight.fighter(&"imp_1").forward().dot((player.position() - fight.fighter(&"imp_1").position()).normalized()), 0.99)
	var late: SimFighter = fight.spawn_actor(&"imp_2")
	assert_not_null(late)
	assert_true(sim.fighters.has(late))
	assert_null(fight.spawn_actor(&"imp_2"), "only once")
	assert_null(fight.spawn_actor(&"nobody"))
	assert_eq(fight.main_boss_id(), &"witch")


func test_start_refuses_a_missing_boss() -> void:
	build(encounter([actor(&"ghost", &"nobody")]))
	assert_not_empty(fight.start(player))
	assert_eq(fight.state, Encounter.State.LOADING)
	assert_eq(sim.fighters.size(), 1, "nothing spawned")


func test_intro_holds_everyone_until_finished() -> void:
	var roster: Dictionary = bosses()
	var witch: BossDefinition = roster[&"witch"]
	var sequence: CinematicSequence = CinematicSequence.new()
	sequence.sequence_id = &"witch_intro"
	witch.intro_sequence = sequence
	build(summoner(), roster)
	var intros: Array = []
	fight.intro_started.connect(func(key: StringName, s: CinematicSequence) -> void: intros.append([key, s.sequence_id]))
	assert_empty(fight.start(player))
	assert_eq(fight.state, Encounter.State.INTRO)
	assert_eq(intros, [[&"summoner", &"witch_intro"]])
	run(120)
	assert_empty(started, "bosses hold during the intro")
	assert_true(player.combatant.cinematic_invulnerable)
	assert_true(fight.fighter(&"summoner").combatant.cinematic_invulnerable)
	assert_almost(fight.fight_seconds, 0.0)
	fight.finish_intro()
	assert_eq(fight.state, Encounter.State.FIGHT)
	assert_false(player.combatant.cinematic_invulnerable)
	assert_false(fight.fighter(&"summoner").combatant.cinematic_invulnerable)
	run(240)
	assert_not_empty(started)
	assert_almost(fight.fight_seconds, 4.0, 0.001)


func test_intro_ends_by_itself_after_the_timeout() -> void:
	var roster: Dictionary = bosses()
	var witch: BossDefinition = roster[&"witch"]
	witch.intro_sequence = CinematicSequence.new()
	begin(summoner(), roster)
	run(int(Encounter.INTRO_TIMEOUT * 60.0) + 2)
	assert_eq(fight.state, Encounter.State.FIGHT)


# --- Tokens in a fight -----------------------------------------------------------------

func test_trio_with_one_token_attacks_one_at_a_time() -> void:
	begin(trio(1))
	var most: int = 0
	var most_holders: int = 0
	for i: int in 2400:
		run(1)
		most = maxi(most, attacking())
		most_holders = maxi(most_holders, fight.tokens.holders().size())
	assert_eq(most, 1, "never two attacks at once")
	assert_eq(most_holders, 1)
	for key: String in ["sister_0", "sister_1", "sister_2"]:
		assert_has(started, "%s:dummy_sweep" % key, "%s gets a turn" % key)


func test_more_tokens_allow_attacks_together() -> void:
	begin(trio(3))
	var most: int = 0
	for i: int in 600:
		run(1)
		most = maxi(most, attacking())
	assert_gt(float(most), 1.0)


func test_token_goes_back_at_recovery_and_on_a_stagger() -> void:
	begin(trio(1))
	run(1)
	assert_eq(fight.tokens.holders(), [&"sister_0"] as Array[StringName])
	var first: SimFighter = fight.fighter(&"sister_0")
	var brain: BossBrain = fight.brain_of(&"sister_0")
	var recovering: bool = false
	for i: int in 240:
		run(1)
		var top: Goal = brain.stack.top()
		if not first.combatant.executor.is_running() and top != null and top.goal_name() == &"recover":
			recovering = true
			break
		assert_true(fight.tokens.has_token(&"sister_0"), "held while the attack runs")
	assert_true(recovering)
	assert_false(fight.tokens.has_token(&"sister_0"), "given back at recovery")
	# The next holder loses it to a stagger.
	var holder: StringName = &""
	for i: int in 600:
		run(1)
		if not fight.tokens.holders().is_empty():
			holder = fight.tokens.holders()[0]
			break
	assert_ne(holder, &"")
	fight.fighter(holder).combatant.begin_stun(1.0)
	run(1)
	assert_false(fight.tokens.has_token(holder))


func test_without_a_token_a_boss_closes_in_but_never_attacks() -> void:
	var roster: Dictionary = bosses()
	var arm: ArmGroupDef = ArmGroupDef.new()
	arm.group_id = &"extra_arm"
	arm.moves = [PlaceholderMoves.dummy_sweep()]
	var witch: BossDefinition = roster[&"witch"]
	witch.arm_groups = [arm]
	begin(encounter([actor(&"witch", &"witch", EncounterActorDef.Role.MAIN, Vector3(0.0, 0.0, -9.0))]), roster)
	assert_true(fight.tokens.request_token(&"someone_else"))
	run(600)
	assert_empty(started)
	var c: Combatant = fight.fighter(&"witch").combatant
	assert_false(c.arm_executor(&"extra_arm") != null and c.arm_executor(&"extra_arm").is_running(), "arms wait for a token too")
	assert_lt(fight.fighter(&"witch").distance_to(player), 8.0, "closes to just outside the band")
	fight.tokens.release_token(&"someone_else")
	run(240)
	assert_not_empty(started)


# --- Going down and the end -------------------------------------------------------------

func test_summoner_fight_ends_on_the_summoners_death() -> void:
	begin(summoner())
	run(10)
	kill(&"imp_1")
	run(10)
	assert_eq(downed, [&"imp_1"] as Array[StringName])
	assert_eq(fight.state, Encounter.State.FIGHT, "a dead summon does not end it")
	var imp: SimFighter = fight.spawn_actor(&"imp_2")
	run(5)
	kill(&"summoner")
	run(1)
	assert_eq(fight.state, Encounter.State.VICTORY)
	assert_eq(outcomes, [Encounter.OUTCOME_VICTORY] as Array[StringName])
	assert_false(imp.combatant.is_dead())
	assert_false(imp.combatant.executor.is_running(), "the survivor stops")
	assert_true(player.combatant.cinematic_invulnerable)
	assert_empty(fight.tokens.holders())
	var attacks: int = started.size()
	run(240)
	assert_eq(started.size(), attacks, "no attacks after the end")
	assert_eq(outcomes.size(), 1)
	assert_null(fight.spawn_actor(&"imp_2"))


func test_all_down_needs_partners_and_arrived_summons_but_no_captives() -> void:
	var d: EncounterDefinition = encounter([
		actor(&"king", &"sister"),
		actor(&"queen", &"sister", EncounterActorDef.Role.PARTNER, Vector3(2.0, 0.0, 0.0), false),
		actor(&"page", &"imp", EncounterActorDef.Role.ADD, Vector3(-2.0, 0.0, 0.0)),
		actor(&"later", &"imp", EncounterActorDef.Role.ADD, Vector3(-3.0, 0.0, 0.0), false),
		actor(&"captive", &"imp", EncounterActorDef.Role.CAPTIVE, Vector3(0.0, 0.0, -4.0)),
	], EncounterDefinition.EndCondition.ALL_DOWN)
	begin(d)
	kill(&"king")
	kill(&"page")
	run(5)
	assert_eq(fight.state, Encounter.State.FIGHT, "the partner has not even arrived")
	assert_not_null(fight.spawn_actor(&"queen"))
	run(5)
	kill(&"queen")
	run(1)
	assert_eq(fight.state, Encounter.State.VICTORY, "the unspawned add and the captive do not count")


func test_main_down_and_player_death_beats_it() -> void:
	begin(encounter([actor(&"witch", &"witch")]))
	kill(&"witch")
	run(1)
	assert_eq(fight.state, Encounter.State.VICTORY)
	outcomes = []
	begin(encounter([actor(&"witch", &"witch")]))
	kill(&"witch")
	player.combatant.health.damage(player.combatant.health.max_hp)
	run(1)
	assert_eq(fight.state, Encounter.State.DEFEAT)
	assert_eq(outcomes, [Encounter.OUTCOME_DEFEAT] as Array[StringName])


func test_the_end_waits_for_a_cinematic() -> void:
	begin(encounter([actor(&"witch", &"witch")]))
	player.combatant.in_cinematic = true
	kill(&"witch")
	run(30)
	assert_eq(fight.state, Encounter.State.FIGHT)
	assert_eq(downed, [&"witch"] as Array[StringName])
	player.combatant.in_cinematic = false
	run(1)
	assert_eq(fight.state, Encounter.State.VICTORY)


func test_survive_counts_only_unpaused_time() -> void:
	var d: EncounterDefinition = encounter([actor(&"witch", &"witch")], EncounterDefinition.EndCondition.SURVIVE_SECONDS)
	d.end_seconds = 2.0
	begin(d)
	run(60)
	fight.timer_paused = true
	run(120)
	assert_eq(fight.state, Encounter.State.FIGHT)
	fight.timer_paused = false
	run(59)
	assert_eq(fight.state, Encounter.State.FIGHT)
	run(1)
	assert_eq(fight.state, Encounter.State.VICTORY)


func test_device_state_ends_the_fight() -> void:
	var sword: ArenaDeviceDef = ArenaDeviceDef.new()
	sword.device_id = &"sword"
	sword.states = PackedStringArray(["stuck", "pulled"])
	sword.initial_state = &"stuck"
	sword.known_to_boss = false
	var arena: ArenaDefinition = ArenaDefinition.new()
	arena.arena_id = &"yard"
	arena.devices = [sword]
	var d: EncounterDefinition = encounter([actor(&"witch", &"witch")], EncounterDefinition.EndCondition.DEVICE_STATE)
	d.arena = arena
	d.end_device_id = &"sword"
	d.end_device_state = &"pulled"
	begin(d)
	assert_eq(fight.device_states[&"sword"], &"stuck")
	assert_false(fight.brain_of(&"witch").fairness.knows_device(&"sword"))
	assert_false(fight.set_device_state(&"sword", &"bent"))
	assert_false(fight.set_device_state(&"lever", &"pulled"))
	run(5)
	assert_eq(fight.state, Encounter.State.FIGHT)
	assert_true(fight.set_device_state(&"sword", &"pulled"))
	assert_eq(fight.brain_of(&"witch").device_states[&"sword"], &"pulled", "the brains see it")
	run(1)
	assert_eq(fight.state, Encounter.State.VICTORY)


# --- Triggers ----------------------------------------------------------------------------

func trigger(down: StringName, target: StringName, phase_index: int, enrage: bool) -> EncounterTrigger:
	var t: EncounterTrigger = EncounterTrigger.new()
	t.down_actor_key = down
	t.target_actor_key = target
	t.phase_index = phase_index
	t.enrage = enrage
	return t


func test_a_dead_summon_changes_the_summoners_phase() -> void:
	var d: EncounterDefinition = summoner()
	d.triggers = [trigger(&"imp_1", &"summoner", 1, false)]
	begin(d)
	run(5)
	kill(&"imp_1")
	run(200)
	assert_eq(fight.brain_of(&"summoner").phase_index, 1, "full HP, but its summon fell")
	assert_false(fight.brain_of(&"summoner").is_enraged)
	assert_false(fight.brain_of(&"summoner").request_phase(0), "phases only move forward")
	assert_false(fight.brain_of(&"summoner").request_phase(2), "no such phase")


func test_survivors_enrage_including_one_that_arrives_later() -> void:
	var d: EncounterDefinition = summoner()
	d.triggers = [trigger(&"", &"", -1, true)]
	begin(d)
	run(5)
	assert_false(fight.brain_of(&"summoner").is_enraged)
	kill(&"imp_1")
	run(2)
	assert_true(fight.brain_of(&"summoner").is_enraged)
	fight.spawn_actor(&"imp_2")
	run(2)
	assert_true(fight.brain_of(&"imp_2").is_enraged)
	assert_eq(fight.brain_of(&"imp_2").downed_actors, [&"imp_1"] as Array[StringName])


func test_trigger_validation() -> void:
	var d: EncounterDefinition = summoner()
	d.triggers = [trigger(&"imp_1", &"summoner", 1, false)]
	assert_empty(d.validate())
	d.triggers = [trigger(&"imp_9", &"summoner", 1, false)]
	assert_not_empty(d.validate())
	d.triggers = [trigger(&"imp_1", &"summoner", -1, false)]
	assert_not_empty(d.validate(), "does nothing")
	d.triggers = [trigger(&"imp_1", &"imp_1", -1, true)]
	assert_not_empty(d.validate())


func test_hud_rows_list_mains_first_and_no_captives() -> void:
	var d: EncounterDefinition = encounter([
		actor(&"page", &"imp", EncounterActorDef.Role.ADD),
		actor(&"captive", &"imp", EncounterActorDef.Role.CAPTIVE),
		actor(&"witch", &"witch"),
		actor(&"twin", &"sister", EncounterActorDef.Role.PARTNER),
	], EncounterDefinition.EndCondition.ALL_DOWN)
	d.actors[3].shared_bar = &"pair"
	var rows: Dictionary = Encounter.hud_rows(d, bosses())
	assert_eq(rows["ids"], [&"witch", &"twin", &"page"] as Array[StringName])
	assert_eq(rows["name_keys"], PackedStringArray(["WITCH", "SISTER", "IMP"]))
	assert_eq(rows["shared_bars"], PackedStringArray(["", "pair", ""]))


# --- Checkpoints, snapshots, retries ------------------------------------------------------

func parted_roster() -> Dictionary:
	var roster: Dictionary = bosses()
	var witch: BossDefinition = roster[&"witch"]
	var arm: BodyPartDef = BodyPartDef.new()
	arm.part_id = &"arm"
	arm.max_hp = 80.0
	witch.parts = [arm]
	witch.phases[1].posture_max_mult = 1.5
	return roster


func arena_with_lever() -> ArenaDefinition:
	var lever: ArenaDeviceDef = ArenaDeviceDef.new()
	lever.device_id = &"lever"
	var arena: ArenaDefinition = ArenaDefinition.new()
	arena.arena_id = &"hall"
	arena.devices = [lever]
	return arena


# A summoner fight taken into phase 2 with some state worth keeping.
func checkpointed() -> EncounterDefinition:
	var d: EncounterDefinition = summoner()
	d.arena = arena_with_lever()
	d.triggers = [trigger(&"imp_1", &"summoner", -1, true)]
	build(d, parted_roster())
	var reached: Array = []
	fight.checkpoint_reached.connect(func(s: EncounterSnapshot) -> void: reached.append(s))
	assert_empty(fight.start(player))
	run(30)
	assert_null(fight.checkpoint)
	fight.set_device_state(&"lever", &"used")
	kill(&"imp_1")
	var witch: Combatant = fight.fighter(&"summoner").combatant
	witch.parts.damage(&"arm", 80.0)
	witch.health.damage(witch.health.max_hp * 0.55)
	player.combatant.health.damage(25.0)
	player.combatant.meter.add_flat(40.0)
	player.combatant.heal_charges = 1
	run(200)
	assert_eq(fight.brain_of(&"summoner").phase_index, 1)
	assert_eq(reached.size(), 1)
	assert_not_null(fight.checkpoint)
	return d


func test_snapshot_round_trips_through_json() -> void:
	checkpointed()
	var saved: Dictionary = fight.checkpoint.to_dict()
	var text: String = JSON.stringify(saved)
	var parsed: Dictionary = JSON.parse_string(text)
	var back: EncounterSnapshot = EncounterSnapshot.from_dict(parsed)
	assert_not_null(back)
	assert_eq(JSON.stringify(back.to_dict()), text)
	assert_eq(back.encounter_id, &"test_fight")
	assert_eq(back.run_seed, RUN_SEED)
	assert_eq(back.actors.size(), 3)
	assert_true(bool(back.actor_entry(&"summoner")["spawned"]))
	assert_false(bool(back.actor_entry(&"imp_2")["spawned"]))
	assert_eq(int(back.actor_entry(&"summoner")["phase"]), 1)
	assert_eq(String(back.devices["lever"]), "used")
	assert_null(EncounterSnapshot.from_dict({}))
	var big: EncounterSnapshot = EncounterSnapshot.new()
	big.run_seed = 9007199254740995
	assert_eq(EncounterSnapshot.from_dict(JSON.parse_string(JSON.stringify(big.to_dict()))).run_seed, 9007199254740995)


func test_retry_restores_every_actor_part_and_device() -> void:
	var d: EncounterDefinition = checkpointed()
	var text: String = JSON.stringify(fight.checkpoint.to_dict())
	var witch_hp: float = fight.fighter(&"summoner").combatant.health.hp
	var first_seed: int = fight.seed_value
	var snapshot: EncounterSnapshot = EncounterSnapshot.from_dict(JSON.parse_string(text))
	var saved_at: Array = snapshot.actor_entry(&"summoner")["position"]
	downed = []
	build(d, parted_roster(), RUN_SEED, 1)
	var restores: Array = []
	fight.restored.connect(func(s: EncounterSnapshot) -> void: restores.append(s))
	# What a lost fight leaves on a reused player.
	player.combatant.cinematic_invulnerable = true
	player.combatant.stun_remaining = 2.0
	assert_empty(fight.start(player, snapshot))
	assert_ne(fight.seed_value, first_seed, "the attempt number changes the seed")
	assert_eq(restores.size(), 1)
	assert_eq(fight.state, Encounter.State.FIGHT)
	assert_false(player.combatant.cinematic_invulnerable, "the player can be hurt again")
	assert_eq(player.combatant.stun_remaining, 0.0)
	var witch: SimFighter = fight.fighter(&"summoner")
	var brain: BossBrain = fight.brain_of(&"summoner")
	assert_eq(brain.phase_index, 1)
	assert_true(brain.is_enrage_forced())
	assert_eq(brain.attack_tokens, fight.tokens)
	assert_almost(witch.combatant.health.hp, 600.0 * 0.45, 0.001)
	assert_almost(witch.combatant.health.hp, witch_hp, 0.001)
	assert_true(witch.combatant.parts.is_broken(&"arm"))
	assert_vec_almost(witch.position(), Vector3(saved_at[0], saved_at[1], saved_at[2]), 0.001)
	assert_true(fight.fighter(&"imp_1").combatant.is_dead())
	assert_eq(fight.downed_actors, [&"imp_1"] as Array[StringName])
	assert_null(fight.fighter(&"imp_2"))
	assert_eq(fight.device_states[&"lever"], &"used")
	assert_almost(player.combatant.health.hp, float(snapshot.player["hp"]), 0.001)
	assert_lt(player.combatant.health.hp, 100000.0 - 24.0)
	assert_almost(player.combatant.meter.value, float(snapshot.player["meter"]), 0.001)
	assert_eq(player.combatant.heal_charges, 1)
	assert_almost(fight.fight_seconds, snapshot.fight_seconds, 0.001)
	var phases: Array = []
	brain.phase_changed.connect(func(a: int, b: int) -> void: phases.append([a, b]))
	run(2)
	assert_empty(phases, "no transition is replayed")
	assert_almost(witch.combatant.posture.max_value, 120.0 * 1.5, 0.001, "the phase's posture applies")
	assert_empty(downed, "an actor already down does not fall again")


func test_a_snapshot_of_another_fight_is_refused() -> void:
	checkpointed()
	var snapshot: EncounterSnapshot = fight.checkpoint
	var other: EncounterDefinition = encounter([actor(&"witch", &"witch")])
	other.encounter_id = &"other"
	build(other)
	assert_not_empty(fight.start(player, snapshot))
	assert_eq(fight.state, Encounter.State.LOADING)


func test_a_phase_can_opt_out_of_the_checkpoint() -> void:
	var roster: Dictionary = bosses()
	var witch: BossDefinition = roster[&"witch"]
	var swap: ArenaSwapSpec = ArenaSwapSpec.new()
	swap.checkpoint = false
	witch.phases[1].arena_transition = swap
	begin(encounter([actor(&"witch", &"witch")]), roster)
	var c: Combatant = fight.fighter(&"witch").combatant
	c.health.damage(c.health.max_hp * 0.6)
	run(5)
	assert_eq(fight.brain_of(&"witch").phase_index, 1)
	assert_null(fight.checkpoint)


# --- Determinism -------------------------------------------------------------------------

func play(seed_of_run: int, attempt: int) -> Array[String]:
	started = []
	build(trio(1), {}, seed_of_run, attempt)
	assert_empty(fight.start(player))
	var log: Array[String] = []
	for i: int in 900:
		run(1)
		log.append(",".join(PackedStringArray(fight.tokens.holders())))
	log.append_array(started)
	return log


func test_same_seed_and_attempt_replay_the_fight() -> void:
	var first: Array[String] = play(RUN_SEED, 0)
	assert_eq(play(RUN_SEED, 0), first)
	assert_ne(play(RUN_SEED, 1), first)
