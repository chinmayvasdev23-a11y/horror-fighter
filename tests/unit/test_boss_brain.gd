extends TestCase
# The boss brain (S3.5): choosing and performing moves, phases and their
# transitions, enrage, branches at markers, the fairness rule for wind-ups,
# states, motion tracks, arm groups and determinism, in the headless
# simulation.

const TICK: float = 1.0 / 60.0
const SEED: int = 9001

var sim: CombatSimulation
var player: SimFighter
var boss: SimFighter
var brain: BossBrain
var started: Array[StringName] = []


func before_each() -> void:
	started = []


# The boss at the origin facing -Z, the player `distance` metres in front.
func setup(definition: BossDefinition, distance: float, run_tier: int = 0, seed_value: int = SEED) -> void:
	started = []
	sim = CombatSimulation.new()
	var pc: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	player = SimFighter.new(&"player", 0, pc)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	player.set_position(Vector3(0.0, 0.0, -distance))
	var bc: Combatant = Combatant.new(&"boss", PlaceholderMoves.dummy_stats(), 1)
	boss = SimFighter.new(&"boss", 1, bc)
	boss.hurt_defs = PlaceholderMoves.dummy_hurt_capsules()
	brain = BossBrain.new(definition, DeterministicRng.new(seed_value), run_tier)
	boss.brain = brain
	sim.add(player)
	sim.add(boss)
	bc.executor.started.connect(_record)


func _record(action: ActionDefinition) -> void:
	started.append(action.action_id)


func run(ticks: int) -> void:
	for i: int in ticks:
		sim.step(TICK)


func entry(action: ActionDefinition, band_min: float, band_max: float, cooldown: float = 0.0, tags: PackedStringArray = PackedStringArray()) -> BossMoveEntry:
	var e: BossMoveEntry = BossMoveEntry.new()
	e.action = action
	e.min_distance = band_min
	e.max_distance = band_max
	e.cooldown = cooldown
	e.max_angle_deg = 90.0
	e.max_consecutive = 3
	e.tags = tags
	return e


func phase(entry_hp: float, pool: Array[BossMoveEntry]) -> BossPhaseDefinition:
	var p: BossPhaseDefinition = BossPhaseDefinition.new()
	p.entry_hp_pct = entry_hp
	p.move_pool = pool
	p.idle_gap_min = 0.4
	p.idle_gap_max = 0.4
	return p


func boss_with(phases: Array[BossPhaseDefinition]) -> BossDefinition:
	var d: BossDefinition = BossDefinition.new()
	d.boss_id = &"test_boss"
	d.height = 2.4
	d.phases = phases
	return d


# One phase with the sweep alone.
func sweep_boss(band_max: float = 6.0, cooldown: float = 2.0) -> BossDefinition:
	var pool: Array[BossMoveEntry] = [entry(PlaceholderMoves.dummy_sweep(), 0.0, band_max, cooldown)]
	var phases: Array[BossPhaseDefinition] = [phase(1.0, pool)]
	return boss_with(phases)


func marked(action: ActionDefinition, marker: float) -> ActionDefinition:
	action.branch_markers = PackedFloat32Array([marker])
	return action


# --- Choosing and attacking ----------------------------------------------------

func test_attacks_in_band_and_starts_cooldown() -> void:
	# 5 m away: the sweep (2.6 m reach) whiffs, so no hit-stop touches the clock.
	setup(sweep_boss(), 5.0)
	run(1)
	assert_eq(started, [&"dummy_sweep"] as Array[StringName])
	assert_eq(brain.state, BossBrain.State.ACTING)
	assert_almost(brain.cooldown_left(&"dummy_sweep"), 2.0)
	assert_eq(brain.last_action_id(), &"dummy_sweep")
	assert_eq(brain.repeat_count(), 1)
	run(60)
	assert_almost(brain.cooldown_left(&"dummy_sweep"), 1.0, 0.02)
	# 1.5 s of sweep, 0.4 s of recovery gap, then nothing until the cooldown ends.
	run(50)
	assert_eq(started.size(), 1, "no second sweep inside the cooldown")
	run(120)
	assert_eq(started.size(), 2, "the sweep again once ready")


func test_approaches_then_attacks() -> void:
	setup(sweep_boss(3.0), 7.0)
	run(1)
	assert_true(started.is_empty())
	assert_lt(boss.velocity.z, -1.0, "walks toward the player")
	run(180)
	assert_has(started, &"dummy_sweep")
	assert_lt(boss.distance_to(player), 3.2)


func test_strafes_while_everything_cools_down() -> void:
	setup(sweep_boss(6.0, 5.0), 5.0)
	var goals: Array[StringName] = []
	for i: int in 200:
		run(1)
		var top: Goal = brain.stack.top()
		if top != null and not goals.has(top.goal_name()):
			goals.append(top.goal_name())
	assert_eq(started.size(), 1)
	assert_has(goals, &"strafe")


# --- Phases --------------------------------------------------------------------

func two_phase_boss() -> BossDefinition:
	var first: Array[BossMoveEntry] = [entry(PlaceholderMoves.dummy_sweep(), 0.0, 6.0, 2.0)]
	var second: Array[BossMoveEntry] = [entry(PlaceholderMoves.dummy_slam(), 0.0, 6.0, 2.0)]
	var p2: BossPhaseDefinition = phase(0.5, second)
	p2.posture_max_mult = 1.5
	p2.posture_regen_mult = 2.0
	p2.transition_poise_immune = true
	p2.transition_sequence = CinematicSequence.new()
	var policy: ReactionConfig = ReactionConfig.new()
	policy.vision_cone_deg = 200.0
	p2.reaction_policy = policy
	var phases: Array[BossPhaseDefinition] = [phase(1.0, first), p2]
	return boss_with(phases)


func test_phase_change_waits_for_the_body_then_for_the_sequence() -> void:
	setup(two_phase_boss(), 5.0)
	var changes: Array = []
	var sequences: Array = []
	brain.phase_changed.connect(func(a: int, b: int) -> void: changes.append([a, b]))
	brain.phase_transition_started.connect(func(i: int, s: CinematicSequence) -> void: sequences.append([i, s]))
	run(1)
	assert_eq(started, [&"dummy_sweep"] as Array[StringName])
	boss.combatant.health.damage(360.0)
	run(30)
	assert_eq(brain.phase_index, 0, "a running move is not cut short")
	assert_true(boss.combatant.executor.is_running())
	run(70)
	assert_eq(brain.phase_index, 1)
	assert_eq(brain.state, BossBrain.State.PHASE_TRANSITION)
	assert_eq(changes, [[0, 1]])
	assert_eq(sequences.size(), 1)
	assert_true(boss.combatant.posture.immune, "poise immune during the transition")
	assert_almost(boss.combatant.posture.max_value, 180.0)
	assert_almost(boss.combatant.posture.regen_mult, 2.0)
	assert_almost(brain.fairness.config.vision_cone_deg, 200.0)
	run(120)
	assert_eq(brain.state, BossBrain.State.PHASE_TRANSITION, "waits for the sequence")
	assert_eq(started.size(), 1)
	brain.finish_transition()
	run(1)
	assert_eq(brain.state, BossBrain.State.NEUTRAL)
	assert_false(boss.combatant.posture.immune)
	run(1)
	assert_eq(started.back(), &"dummy_slam", "the new phase's pool")


func test_phase_without_sequence_goes_on_at_once() -> void:
	var d: BossDefinition = two_phase_boss()
	d.phases[1].transition_sequence = null
	setup(d, 5.0)
	boss.combatant.health.damage(400.0)
	run(1)
	assert_eq(brain.phase_index, 1)
	run(2)
	assert_eq(started, [&"dummy_slam"] as Array[StringName])


func test_phases_above_the_run_tier_are_skipped() -> void:
	var empty: Array[BossMoveEntry] = []
	var gated: BossPhaseDefinition = phase(0.5, empty)
	gated.min_run_tier = 2
	var phases: Array[BossPhaseDefinition] = [phase(1.0, empty), gated, phase(0.3, empty)]
	setup(boss_with(phases), 5.0, 0)
	assert_eq(brain.phase_for(0.4), 0)
	assert_eq(brain.phase_for(0.25), 2)
	setup(boss_with(phases), 5.0, 2)
	assert_eq(brain.phase_for(0.4), 1)


func test_phase_change_never_interrupts_a_cinematic() -> void:
	var d: BossDefinition = two_phase_boss()
	d.phases[1].transition_sequence = null
	setup(d, 5.0)
	boss.combatant.in_cinematic = true
	boss.combatant.health.damage(400.0)
	run(30)
	assert_eq(brain.state, BossBrain.State.CINEMATIC)
	assert_eq(brain.phase_index, 0)
	boss.combatant.in_cinematic = false
	run(1)
	assert_eq(brain.phase_index, 1)


# A transition sequence that locks the boss in a cinematic does not end the
# transition early or leave posture immune afterwards.
func test_cinematic_inside_a_transition_keeps_it() -> void:
	setup(two_phase_boss(), 5.0)
	boss.combatant.health.damage(400.0)
	run(100)
	assert_eq(brain.state, BossBrain.State.PHASE_TRANSITION)
	boss.combatant.in_cinematic = true
	run(30)
	assert_eq(brain.state, BossBrain.State.PHASE_TRANSITION)
	assert_true(boss.combatant.posture.immune)
	brain.finish_transition()
	run(5)
	assert_eq(brain.state, BossBrain.State.PHASE_TRANSITION, "held while the cinematic runs")
	boss.combatant.in_cinematic = false
	run(1)
	assert_eq(brain.state, BossBrain.State.NEUTRAL)
	assert_false(boss.combatant.posture.immune)


# --- Enrage ----------------------------------------------------------------------

func enraging_boss(hp_threshold: float, after_seconds: float) -> BossDefinition:
	var d: BossDefinition = sweep_boss()
	var e: EnrageConfig = EnrageConfig.new()
	e.hp_threshold = hp_threshold
	e.after_seconds = after_seconds
	e.cadence_mult = 1.2
	e.idle_gap_mult = 0.5
	d.phases[0].enrage = e
	return d


func test_enrage_at_low_hp_speeds_cooldowns() -> void:
	setup(enraging_boss(0.25, -1.0), 5.0)
	var fired: Array = []
	brain.enraged.connect(func(i: int) -> void: fired.append(i))
	boss.combatant.health.damage(480.0)
	run(1)
	assert_true(brain.is_enraged)
	assert_eq(fired, [0])
	run(60)
	assert_almost(brain.cooldown_left(&"dummy_sweep"), 2.0 - 1.2, 0.02)


func test_enrage_on_timer_and_on_request() -> void:
	setup(enraging_boss(0.0, 1.0), 5.0)
	run(55)
	assert_false(brain.is_enraged)
	run(10)
	assert_true(brain.is_enraged)
	setup(sweep_boss(), 5.0)
	run(5)
	assert_false(brain.is_enraged)
	brain.enrage_now()
	run(1)
	assert_true(brain.is_enraged)


# --- Branches ----------------------------------------------------------------------

func branching_boss(marker: float, condition: BranchRule.Condition) -> BossDefinition:
	var e: BossMoveEntry = entry(marked(PlaceholderMoves.dummy_sweep(), marker), 0.0, 6.0, 2.0)
	var rule: BranchRule = BranchRule.new()
	rule.marker_index = 0
	rule.condition = condition
	rule.next_action = PlaceholderMoves.dummy_slam()
	e.branches.append(rule)
	var pool: Array[BossMoveEntry] = [e]
	var p: BossPhaseDefinition = phase(1.0, pool)
	var sure: ReactionConfig = ReactionConfig.new()
	sure.punish_base_chance = 1.0
	p.reaction_policy = sure
	var phases: Array[BossPhaseDefinition] = [p]
	return boss_with(phases)


func test_chains_at_a_marker() -> void:
	setup(branching_boss(0.8, BranchRule.Condition.ALWAYS), 5.0)
	var taken: Array = []
	brain.branch_taken.connect(func(a: ActionDefinition, _r: BranchRule) -> void: taken.append(a.action_id))
	run(48)
	assert_eq(started, [&"dummy_sweep"] as Array[StringName])
	run(5)
	assert_eq(started, [&"dummy_sweep", &"dummy_slam"] as Array[StringName])
	assert_eq(taken, [&"dummy_sweep"])
	assert_eq(brain.stack.top().goal_name(), &"attack", "the follow-up belongs to the same attack")


func expose_player() -> void:
	player.combatant.set_vulnerability(Combatant.VULNERABLE_HEAL, &"", true)
	player.combatant.clock.local_time += 0.3


func test_wind_up_never_cancels_into_a_punish() -> void:
	# Marker at 0.2 s, inside the sweep's wind-up (active from 0.5 s).
	setup(branching_boss(0.2, BranchRule.Condition.PLAYER_HEALING), 5.0)
	expose_player()
	run(60)
	assert_eq(started, [&"dummy_sweep"] as Array[StringName])
	# The same rule after the active part chains.
	setup(branching_boss(0.8, BranchRule.Condition.PLAYER_HEALING), 5.0)
	expose_player()
	run(60)
	assert_eq(started, [&"dummy_sweep", &"dummy_slam"] as Array[StringName])


func test_exposure_reaches_the_scorer_only_through_fairness() -> void:
	setup(sweep_boss(), 5.0)
	player.combatant.set_vulnerability(Combatant.VULNERABLE_HEAL, &"", true)
	var context: MoveContext = brain.move_context(boss, player, brain.fairness.update(boss, player, Callable(), brain.rng))
	assert_eq(context.vulnerability_tag, &"", "inside the punish delay")
	assert_almost(context.distance, 5.0)
	assert_almost(context.angle_deg, 0.0)
	player.set_position(Vector3(0.0, 0.0, 5.0))
	assert_almost(BossBrain.angle_to(boss, player.position()), 180.0)


func test_overhead_is_measured_in_the_boss_frame() -> void:
	setup(sweep_boss(), 5.0)
	assert_false(BossBrain.is_overhead(boss, Vector3(0.0, 0.0, -2.0)))
	assert_true(BossBrain.is_overhead(boss, Vector3(0.0, 4.0, -1.0)))
	# A crawler on a ceiling: its up is world down, so the floor below is overhead.
	boss.xform = Transform3D(Basis(Vector3.FORWARD, PI), Vector3(0.0, 5.0, 0.0))
	assert_true(BossBrain.is_overhead(boss, Vector3(0.0, 0.0, -1.0)))


# --- States ---------------------------------------------------------------------

func test_stagger_posture_break_and_death_clear_the_stack() -> void:
	setup(sweep_boss(), 5.0)
	run(1)
	boss.combatant.begin_stun(0.5)
	run(1)
	assert_eq(brain.state, BossBrain.State.STAGGERED)
	assert_true(brain.stack.is_empty())
	run(40)
	assert_ne(brain.state, BossBrain.State.STAGGERED)
	boss.combatant.posture.add(1000.0)
	run(1)
	assert_eq(brain.state, BossBrain.State.POSTURE_BROKEN)
	assert_true(brain.stack.is_empty())
	boss.combatant.health.damage(1000.0)
	run(1)
	assert_eq(brain.state, BossBrain.State.DEAD)
	assert_vec_almost(boss.velocity, Vector3.ZERO)


func test_intro_holds_until_the_fight_begins() -> void:
	setup(sweep_boss(), 5.0)
	brain.hold_for_intro()
	run(30)
	assert_eq(brain.state, BossBrain.State.INTRO)
	assert_true(started.is_empty())
	brain.begin_fight()
	run(1)
	assert_eq(started, [&"dummy_sweep"] as Array[StringName])


func test_shakes_off_a_climber() -> void:
	var pool: Array[BossMoveEntry] = [entry(PlaceholderMoves.dummy_slam(), 0.0, 99.0, 0.0, PackedStringArray(["vs_climbing"]))]
	var phases: Array[BossPhaseDefinition] = [phase(1.0, pool)]
	setup(boss_with(phases), 1.0)
	run(10)
	assert_true(started.is_empty(), "never picked without a climber")
	brain.player_climbing = true
	run(1)
	assert_eq(started, [&"dummy_slam"] as Array[StringName])
	assert_eq(brain.stack.top().goal_name(), &"shake_off")


# --- Motion tracks ---------------------------------------------------------------

func track_boss() -> BossDefinition:
	var d: BossDefinition = sweep_boss()
	var track: MotionTrackDef = MotionTrackDef.new()
	track.track_id = &"walk"
	track.length = 1.0
	var path: Curve3D = Curve3D.new()
	path.add_point(Vector3.ZERO)
	path.add_point(Vector3(0.0, 0.0, -4.0))
	track.root_path = path
	var attack: MotionWindowDef = MotionWindowDef.new()
	attack.kind = MotionWindowDef.Kind.ATTACK
	attack.start = 0.2
	attack.end = 0.4
	attack.action = PlaceholderMoves.dummy_slam()
	var open: MotionWindowDef = MotionWindowDef.new()
	open.kind = MotionWindowDef.Kind.VULNERABLE
	open.start = 0.6
	open.end = 0.8
	track.windows.append(attack)
	track.windows.append(open)
	d.motion_tracks.append(track)
	return d


func test_track_drives_the_body_and_hands_back_at_its_end() -> void:
	setup(track_boss(), 8.0)
	var ended: Array = []
	brain.track_ended.connect(func(t: MotionTrackDef) -> void: ended.append(t.track_id))
	assert_false(brain.play_track(&"missing"))
	assert_true(brain.play_track(&"walk"))
	assert_eq(brain.state, BossBrain.State.TRACK)
	run(31)
	assert_eq(started, [&"dummy_slam"] as Array[StringName], "the attack window's move")
	assert_almost(boss.position().z, -2.0, 0.2)
	run(40)
	assert_ne(brain.state, BossBrain.State.TRACK)
	assert_eq(ended, [&"walk"])


func test_track_hands_back_at_a_window() -> void:
	setup(track_boss(), 8.0)
	brain.play_track(&"walk", MotionWindowDef.Kind.VULNERABLE)
	run(30)
	assert_eq(brain.state, BossBrain.State.TRACK)
	run(15)
	assert_ne(brain.state, BossBrain.State.TRACK)


func test_a_stagger_or_cinematic_ends_the_track_and_reports_it() -> void:
	setup(track_boss(), 8.0)
	var ended: Array = []
	brain.track_ended.connect(func(t: MotionTrackDef) -> void: ended.append(t.track_id))
	brain.play_track(&"walk")
	run(5)
	boss.combatant.stun_remaining = 0.3
	run(1)
	assert_eq(brain.state, BossBrain.State.STAGGERED)
	assert_eq(ended, [&"walk"])
	assert_false(brain.track_player.is_playing())
	run(30)
	brain.play_track(&"walk")
	run(2)
	boss.combatant.in_cinematic = true
	run(1)
	assert_eq(brain.state, BossBrain.State.CINEMATIC)
	assert_eq(ended, [&"walk", &"walk"])


func test_a_new_track_reports_the_end_of_the_old_one() -> void:
	setup(track_boss(), 8.0)
	var ended: Array = []
	brain.track_ended.connect(func(t: MotionTrackDef) -> void: ended.append(t.track_id))
	brain.play_track(&"walk")
	run(5)
	assert_true(brain.play_track(&"walk"))
	assert_eq(ended, [&"walk"])
	assert_eq(brain.state, BossBrain.State.TRACK)


# A phase with a transition sequence and a scripted track (the S3.10 colossus
# rising into phase 2): the sequence's motion-track step hands the body to the
# track during the transition.
func transition_track_boss() -> BossDefinition:
	var d: BossDefinition = two_phase_boss()
	var track: MotionTrackDef = MotionTrackDef.new()
	track.track_id = &"rise"
	track.length = 1.0
	d.motion_tracks.append(track)
	return d


func test_a_track_inside_a_transition_keeps_it() -> void:
	setup(transition_track_boss(), 5.0)
	boss.combatant.health.damage(400.0)
	run(100)
	assert_eq(brain.state, BossBrain.State.PHASE_TRANSITION)
	assert_true(brain.play_track(&"rise"))
	run(5)
	assert_eq(brain.state, BossBrain.State.TRACK)
	assert_true(boss.combatant.posture.immune, "still poise immune on the track")
	run(70)
	assert_eq(brain.state, BossBrain.State.PHASE_TRANSITION, "back to the transition after the track")
	assert_true(boss.combatant.posture.immune)
	brain.finish_transition()
	run(1)
	assert_eq(brain.state, BossBrain.State.NEUTRAL)
	assert_false(boss.combatant.posture.immune)


func test_a_stagger_or_cinematic_on_a_transition_track_keeps_the_transition() -> void:
	setup(transition_track_boss(), 5.0)
	var ended: Array = []
	brain.track_ended.connect(func(t: MotionTrackDef) -> void: ended.append(t.track_id))
	boss.combatant.health.damage(400.0)
	run(100)
	brain.play_track(&"rise")
	run(5)
	boss.combatant.stun_remaining = 0.3
	run(2)
	assert_eq(ended, [&"rise"])
	assert_eq(brain.state, BossBrain.State.PHASE_TRANSITION)
	assert_true(boss.combatant.posture.immune)
	run(30)
	brain.play_track(&"rise")
	run(2)
	boss.combatant.in_cinematic = true
	run(1)
	assert_eq(ended, [&"rise", &"rise"])
	assert_eq(brain.state, BossBrain.State.PHASE_TRANSITION)
	brain.finish_transition()
	boss.combatant.in_cinematic = false
	run(1)
	assert_eq(brain.state, BossBrain.State.NEUTRAL)
	assert_false(boss.combatant.posture.immune)


# --- Arms, actor wiring, determinism -----------------------------------------------

func test_arm_groups_swing_one_at_a_time() -> void:
	var empty: Array[BossMoveEntry] = []
	var phases: Array[BossPhaseDefinition] = [phase(1.0, empty)]
	var d: BossDefinition = boss_with(phases)
	for id: StringName in [&"arm_a", &"arm_b"]:
		var g: ArmGroupDef = ArmGroupDef.new()
		g.group_id = id
		g.moves.append(PlaceholderMoves.dummy_sweep())
		d.arm_groups.append(g)
	setup(d, 2.0)
	brain.arm_gap_min = 0.1
	brain.arm_gap_max = 0.2
	var most: int = 0
	for i: int in 240:
		run(1)
		var running: int = 0
		for id: StringName in [&"arm_a", &"arm_b"]:
			var ex: ActionExecutor = boss.combatant.arm_executor(id)
			if ex != null and ex.is_running():
				running += 1
		most = maxi(most, running)
	assert_eq(most, 1, "an arm swung, never two at once")
	assert_true(started.is_empty(), "the body itself stayed free")


func test_actor_copies_the_phase() -> void:
	setup(two_phase_boss(), 5.0)
	var actor: CombatActor = CombatActor.new()
	actor.fighter = boss
	brain.phase_index = 1
	actor.before_step()
	assert_eq(actor.phase_index, 1)
	actor.free()


func test_same_seed_same_fight() -> void:
	var runs: Array = []
	for attempt: int in 2:
		var pool: Array[BossMoveEntry] = [
			entry(PlaceholderMoves.dummy_sweep(), 0.0, 6.0, 1.0),
			entry(PlaceholderMoves.dummy_delayed(), 0.0, 6.0, 1.0),
			entry(PlaceholderMoves.dummy_shockwave(), 4.0, 8.0, 1.0),
		]
		var phases: Array[BossPhaseDefinition] = [phase(1.0, pool)]
		setup(boss_with(phases), 6.0)
		run(900)
		runs.append(started.duplicate())
	var first: Array = runs[0]
	assert_gt(first.size(), 4)
	assert_eq(runs[0], runs[1])
