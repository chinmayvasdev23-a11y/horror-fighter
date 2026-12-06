extends TestCase
# Specials in the fight (S3.7): confirm, lock, alignment, the sequence
# choice, the damage split and lethality, prompts, bypass, clash and exit,
# in the headless simulation.

const TICK: float = 1.0 / 60.0

var sim: CombatSimulation
var player: SimFighter
var dummy: SimFighter
var runner: SpecialRunner
var special: SpecialDefinition
var events: Array = []


# The lambdas below use this test's members, so the runner holds the test:
# drop it after each test to break the cycle.
func after_each() -> void:
	if runner != null:
		runner.abort()
	runner = null
	sim = null
	player = null
	dummy = null


# The player at the origin facing -Z, the dummy `distance` metres in front.
func setup(distance: float = 1.8, dummy_stats: CombatantStats = null) -> void:
	events = []
	sim = CombatSimulation.new()
	var pc: Combatant = Combatant.new(&"player", PlaceholderMoves.player_stats(), 0)
	pc.is_player = true
	player = SimFighter.new(&"player", 0, pc)
	player.hurt_defs = PlaceholderMoves.player_hurt_capsules()
	var stats: CombatantStats = dummy_stats if dummy_stats != null else PlaceholderMoves.dummy_stats()
	var dc: Combatant = Combatant.new(&"dummy", stats, 1)
	dummy = SimFighter.new(&"dummy", 1, dc)
	dummy.hurt_defs = PlaceholderMoves.dummy_hurt_capsules()
	dummy.set_position(Vector3(0.0, 0.0, -distance))
	dummy.face(Vector3.BACK)
	sim.add(player)
	sim.add(dummy)
	runner = SpecialRunner.new(sim)
	special = make_special()
	runner.register_special(&"player", special)
	runner.lock_started.connect(func(a: StringName, v: StringName, s: CinematicSequence) -> void: events.append(["lock", a, v, s.sequence_id if s != null else &""]))
	runner.lock_ended.connect(func(a: StringName, v: StringName, reason: StringName) -> void: events.append(["end", a, v, reason]))
	runner.burst_landed.connect(func(a: StringName, v: StringName, hp: float) -> void: events.append(["burst", a, v, hp]))
	runner.alignment_failed.connect(func(a: StringName, v: StringName) -> void: events.append(["align_failed", a, v]))
	runner.clash_ended.connect(func(w: StringName, l: StringName) -> void: events.append(["clash", w, l]))


# wait 0.5 s, the whole climax, wait 0.5 s.
func sequence(id: StringName, extra: Array = []) -> CinematicSequence:
	var q: CinematicSequence = CinematicSequence.new()
	q.sequence_id = id
	var w: WaitStep = WaitStep.new()
	w.seconds = 0.5
	q.steps.append(w)
	for s: SequenceStep in extra:
		q.steps.append(s)
	var d: DamageStep = DamageStep.new()
	d.source = SpecialStage.ATTACKER
	d.target = SpecialStage.VICTIM
	d.max_hp_share = 1.0
	if not extra.is_empty() and extra[0] is PromptStep:
		d.brace_result = (extra[0] as PromptStep).result_name()
	q.steps.append(d)
	var w2: WaitStep = WaitStep.new()
	w2.seconds = 0.5
	q.steps.append(w2)
	return q


func make_special() -> SpecialDefinition:
	var s: SpecialDefinition = PlaceholderMoves.player_special()
	s.full_sequence = sequence(&"full")
	s.snap_sequence = sequence(&"snap")
	return s


func prompt(id: StringName, action: StringName) -> PromptStep:
	var p: PromptStep = PromptStep.new()
	p.result_id = id
	p.action = action
	p.window = 0.3
	return p


func run(ticks: int) -> void:
	for i: int in ticks:
		var results: Array[HitResult] = sim.step(TICK)
		runner.step(results, TICK)


func fire(f: SimFighter, s: SpecialDefinition) -> void:
	f.combatant.meter.add_flat(100.0)
	assert_true(f.combatant.start_action(s.opener), "opener starts")


func run_until_lock(limit: int = 60) -> void:
	for i: int in limit:
		run(1)
		if runner.is_locked():
			return


func first_event(kind: String) -> Array:
	for e: Array in events:
		if e[0] == kind:
			return e
	return []


# --- Confirm and lock -----------------------------------------------------------

func test_clean_hit_locks_both_and_places_the_victim() -> void:
	setup()
	fire(player, special)
	run_until_lock()
	assert_true(runner.is_locked())
	assert_eq(first_event("lock"), ["lock", &"player", &"dummy", &"full"])
	for f: SimFighter in [player, dummy]:
		assert_true(f.combatant.in_cinematic)
		assert_true(f.combatant.cinematic_invulnerable)
		assert_false(f.combatant.executor.is_running(), "actions stop at the lock")
	var spot: Vector3 = runner.stage.combat_anchor * special.pair_offset
	assert_vec_almost(dummy.position(), spot, 0.001, "victim at the pair offset")
	assert_gt(dummy.forward().dot(player.position() - dummy.position()), 0.0, "victim faces the attacker")


func test_damage_split_confirm_then_climax() -> void:
	setup()
	var hp_seen: Array = []
	runner.confirmed.connect(func(_a: StringName, _v: StringName, _s: SpecialDefinition) -> void: hp_seen.append(dummy.combatant.health.hp))
	fire(player, special)
	run_until_lock()
	# The opener's own payload is resolved by the simulation; the special's
	# share comes on top: 22% of 600 = 132, 20% at the confirm.
	var before: float = hp_seen[0]
	assert_almost(dummy.combatant.health.hp, before - 26.4, 0.01, "confirm share")
	run(70)
	assert_false(runner.is_locked())
	assert_almost(dummy.combatant.health.hp, before - 132.0, 0.01, "confirm plus climax")


func test_low_hp_attacker_uses_the_low_hp_share() -> void:
	setup()
	player.combatant.health.hp = 20.0
	var hp_seen: Array = []
	runner.confirmed.connect(func(_a: StringName, _v: StringName, _s: SpecialDefinition) -> void: hp_seen.append(dummy.combatant.health.hp))
	fire(player, special)
	run_until_lock()
	run(70)
	var before: float = hp_seen[0]
	assert_almost(dummy.combatant.health.hp, before - 180.0, 0.01, "30% of 600")


func test_first_use_in_a_phase_is_full_then_snap() -> void:
	setup()
	var phase: Array = [0]
	runner.phase_provider = func() -> int: return phase[0]
	for i: int in 3:
		if i == 2:
			phase[0] = 1
		fire(player, special)
		run_until_lock()
		run(80)
		player.set_position(Vector3.ZERO)
		dummy.set_position(Vector3(0.0, 0.0, -1.8))
	var played: Array = []
	for e: Array in events:
		if e[0] == "lock":
			played.append(e[3])
	assert_eq(played, [&"full", &"snap", &"full"], "full, snap, then full again in a new phase")
	assert_eq(runner.uses(&"player", special, 0), 2)


func test_lethal_plays_the_finisher() -> void:
	setup()
	special.finisher_sequence = sequence(&"finisher")
	dummy.combatant.health.hp = 140.0
	fire(player, special)
	run_until_lock()
	assert_eq(first_event("lock")[3], &"finisher")
	run(70)
	assert_true(dummy.combatant.is_dead())
	assert_false(runner.is_locked())


func test_lethal_on_the_confirm_without_finisher_ends_at_once() -> void:
	setup()
	dummy.combatant.health.hp = 40.0
	fire(player, special)
	run_until_lock()
	assert_true(dummy.combatant.is_dead(), "the confirm share kills")
	assert_eq(first_event("end")[3], SpecialRunner.END_NO_SEQUENCE)
	assert_false(runner.is_locked())
	assert_false(player.combatant.in_cinematic)


func test_an_armoured_hit_does_not_confirm() -> void:
	setup()
	# Only a clean hit confirms: an ARMORED outcome does not.
	var armour: ArmorWindow = ArmorWindow.new()
	armour.start = 0.0
	armour.end = 2.0
	armour.poise_bonus = 999.0
	armour.damage_reduction = 0.5
	var stand: ActionDefinition = ActionDefinition.new()
	stand.action_id = &"stand"
	stand.total_duration = 2.0
	stand.armor_windows.append(armour)
	dummy.combatant.start_action(stand)
	var outcomes: Array = []
	fire(player, special)
	for i: int in 60:
		var results: Array[HitResult] = sim.step(TICK)
		for r: HitResult in results:
			outcomes.append(r.outcome)
		runner.step(results, TICK)
	assert_has(outcomes, HitResult.Outcome.ARMORED)
	assert_true(events.is_empty(), "no lock on an armoured hit")


# --- Bypass, alignment, busy lock -------------------------------------------------

func test_giant_takes_an_in_arena_burst() -> void:
	var stats: CombatantStats = PlaceholderMoves.dummy_stats()
	stats.mass_class = CombatantStats.MassClass.GIANT
	setup(1.8, stats)
	fire(player, special)
	run(60)
	assert_false(runner.is_locked())
	var burst: Array = first_event("burst")
	assert_eq(burst.slice(0, 3), ["burst", &"player", &"dummy"])
	assert_almost(burst[3], 108.0, 0.01, "18% of 600")
	assert_false(dummy.combatant.in_cinematic)


func test_airborne_and_wall_pinned_bypass() -> void:
	setup()
	dummy.combatant.airborne = true
	assert_eq(runner.bypass_flags(dummy), SpecialDefinition.BYPASS_AIRBORNE)
	dummy.combatant.airborne = false
	runner.wall_pinned_check = func(f: SimFighter) -> bool: return f.id == &"dummy"
	assert_eq(runner.bypass_flags(dummy), SpecialDefinition.BYPASS_WALL_PINNED)
	special.bypass_for = 0
	fire(player, special)
	run_until_lock()
	assert_true(runner.is_locked(), "a special that bypasses nothing still locks")


func test_failed_alignment_staggers_without_a_cinematic() -> void:
	setup()
	var asked: Array = []
	runner.clearance_check = func(at: Vector3, radius: float) -> bool:
		asked.append([at, radius])
		return false
	fire(player, special)
	run(60)
	assert_eq(asked.size(), 1)
	assert_almost(asked[0][1], special.clearance_radius)
	assert_eq(first_event("align_failed"), ["align_failed", &"player", &"dummy"])
	assert_false(runner.is_locked())
	assert_false(dummy.combatant.in_cinematic)
	assert_true(first_event("lock").is_empty())


func test_busy_lock_leaves_an_ordinary_hit() -> void:
	setup()
	dummy.combatant.in_cinematic = true
	fire(player, special)
	run(60)
	assert_false(runner.is_locked())
	assert_true(events.is_empty())


# --- Lock, bystanders and exit ------------------------------------------------------

func test_bystanders_slow_and_invulnerability_outlasts_the_lock() -> void:
	setup()
	var bc: Combatant = Combatant.new(&"bystander", PlaceholderMoves.dummy_stats(), 1)
	var bystander: SimFighter = SimFighter.new(&"bystander", 1, bc)
	bystander.set_position(Vector3(6.0, 0.0, 0.0))
	sim.add(bystander)
	fire(player, special)
	run_until_lock()
	assert_almost(bc.clock.current_scale(), special.bystander_time_scale)
	assert_almost(player.combatant.clock.lock_scale, 1.0, 0.0001, "the locked fighters are not slowed")
	assert_almost(sim.lock_scale, special.bystander_time_scale, 0.0001, "projectiles and hazards too (S3.15d)")
	# Something else speeds the bystander up during the lock (a trio member
	# falls): the exit must keep that.
	bc.clock.base_scale = 1.3
	for i: int in 200:
		run(1)
		if not runner.is_locked():
			break
	assert_false(runner.is_locked())
	assert_almost(bc.clock.lock_scale, 1.0, 0.0001, "bystander clock restored")
	assert_almost(sim.lock_scale, 1.0, 0.0001)
	assert_almost(bc.clock.base_scale, 1.3, 0.0001, "a change made during the lock survives the exit")
	assert_false(player.combatant.in_cinematic)
	assert_true(player.combatant.cinematic_invulnerable, "invulnerable just after the exit")
	assert_true(dummy.combatant.cinematic_invulnerable)
	run(int(special.invuln_after / TICK) + 1)
	assert_false(player.combatant.cinematic_invulnerable)
	assert_false(dummy.combatant.cinematic_invulnerable)


func test_abort_is_idempotent() -> void:
	setup()
	fire(player, special)
	run_until_lock()
	runner.abort()
	runner.abort()
	var ends: int = 0
	for e: Array in events:
		if e[0] == "end":
			ends += 1
			assert_eq(e[3], SpecialRunner.ABORT_REQUESTED)
	assert_eq(ends, 1)
	assert_false(runner.is_locked())
	assert_false(dummy.combatant.in_cinematic)


func test_abort_from_lock_started_plays_no_sequence() -> void:
	setup()
	runner.lock_started.connect(func(_a: StringName, _v: StringName, _s: CinematicSequence) -> void: runner.abort())
	fire(player, special)
	run(60)
	assert_false(runner.is_locked())
	assert_false(runner.sequencer.is_running(), "no sequence runs on a freed lock")
	assert_false(dummy.combatant.in_cinematic)
	assert_eq(first_event("end")[3], SpecialRunner.ABORT_REQUESTED)


func test_abort_from_confirmed_stops_the_special() -> void:
	setup()
	runner.confirmed.connect(func(_a: StringName, _v: StringName, _s: SpecialDefinition) -> void: runner.abort())
	fire(player, special)
	run(60)
	assert_false(runner.is_locked())
	assert_false(runner.sequencer.is_running())
	assert_true(first_event("lock").is_empty(), "the lock never starts")
	assert_false(player.combatant.in_cinematic)


# --- Prompts ----------------------------------------------------------------------

func test_brace_prompt_cuts_the_climax() -> void:
	setup()
	special.full_sequence = sequence(&"full", [prompt(&"brace", &"guard")])
	var hp_seen: Array = []
	runner.confirmed.connect(func(_a: StringName, _v: StringName, _s: SpecialDefinition) -> void: hp_seen.append(dummy.combatant.health.hp))
	fire(player, special)
	run_until_lock()
	for i: int in 60:
		run(1)
		if runner.stage != null and runner.stage.open_prompt == &"guard":
			runner.press(&"guard")
			break
	run(90)
	var climax: float = 132.0 - 26.4
	assert_almost(dummy.combatant.health.hp, hp_seen[0] - 26.4 - climax * 0.7, 0.01, "brace takes 30% off")


func test_resonance_adds_posture_for_a_player_attacker() -> void:
	setup()
	special.full_sequence = sequence(&"full", [prompt(SpecialRunner.RESONANCE_RESULT, InputActions.ATTACK_LIGHT)])
	# The brace link sequence() adds is not wanted here.
	(special.full_sequence.steps[2] as DamageStep).brace_result = &""
	fire(player, special)
	run_until_lock()
	var posture_before: float = -1.0
	for i: int in 60:
		run(1)
		if runner.stage != null and runner.stage.open_prompt == InputActions.ATTACK_LIGHT:
			posture_before = dummy.combatant.posture.value
			runner.press(InputActions.ATTACK_LIGHT)
			break
	assert_gt(posture_before, -1.0, "the prompt opened")
	for i: int in 120:
		run(1)
		if not runner.is_locked():
			break
	assert_almost(dummy.combatant.posture.value, posture_before + 0.10 * dummy.combatant.posture.max_value, 0.01)


# --- Clash ------------------------------------------------------------------------

func boss_special() -> SpecialDefinition:
	var s: SpecialDefinition = make_special()
	s.special_id = &"dummy_special"
	s.owner_kind = SpecialDefinition.Owner.BOSS
	return s


func test_clash_press_wins_and_the_loser_is_refunded() -> void:
	setup()
	var theirs: SpecialDefinition = boss_special()
	runner.register_special(&"dummy", theirs)
	fire(player, special)
	fire(dummy, theirs)
	var clashed: bool = false
	for i: int in 60:
		run(1)
		if runner.in_clash():
			clashed = true
			break
	assert_true(clashed, "openers in armour together clash")
	assert_true(player.combatant.in_cinematic)
	assert_true(dummy.combatant.in_cinematic)
	var meter_before: float = player.combatant.meter.value
	runner.press_clash(&"dummy")
	run(int(theirs.clash_duration / TICK) - 3)
	assert_true(runner.in_clash(), "the struggle lasts clash_duration")
	run(5)
	assert_eq(first_event("clash"), ["clash", &"dummy", &"player"])
	assert_almost(player.combatant.meter.value, meter_before + 50.0, 0.01, "half the cost back")
	assert_eq(first_event("lock").slice(0, 3), ["lock", &"dummy", &"player"], "the winner's special confirms")


func test_clash_without_input_goes_to_the_higher_meter() -> void:
	setup()
	var theirs: SpecialDefinition = boss_special()
	runner.register_special(&"dummy", theirs)
	theirs.clash_answer_time = -1.0
	fire(player, special)
	fire(dummy, theirs)
	dummy.combatant.meter.add_flat(30.0)
	run(int((0.2 + theirs.clash_duration) / TICK) + 2)
	assert_eq(first_event("clash"), ["clash", &"dummy", &"player"])


# S3.7b: a boss answers the clash on its own clock; the player wins only by
# pressing first.
func test_boss_answers_the_clash_on_its_time() -> void:
	setup()
	var theirs: SpecialDefinition = boss_special()
	theirs.clash_answer_time = 0.4
	runner.register_special(&"dummy", theirs)
	fire(player, special)
	fire(dummy, theirs)
	player.combatant.meter.add_flat(50.0)
	run(int((0.2 + theirs.clash_duration) / TICK) + 2)
	assert_eq(first_event("clash"), ["clash", &"dummy", &"player"], "the boss's answer beats the higher meter")


func test_player_press_before_the_boss_answer_wins() -> void:
	setup()
	var theirs: SpecialDefinition = boss_special()
	theirs.clash_answer_time = 0.4
	runner.register_special(&"dummy", theirs)
	fire(player, special)
	fire(dummy, theirs)
	dummy.combatant.meter.add_flat(50.0)
	run_until_lock()
	assert_true(runner.in_clash())
	run(int(0.2 / TICK))
	runner.press_clash(&"player")
	run(int(theirs.clash_duration / TICK) + 2)
	assert_eq(first_event("clash"), ["clash", &"player", &"dummy"])


# S3.7b: openers aimed at different fighters far apart never clash (D-32).
func test_openers_out_of_clash_range_do_not_clash() -> void:
	setup(8.0)
	var theirs: SpecialDefinition = boss_special()
	runner.register_special(&"dummy", theirs)
	fire(player, special)
	fire(dummy, theirs)
	for i: int in 30:
		run(1)
		assert_false(runner.in_clash(), "8 m is beyond the 6 m clash range")


func test_openers_far_apart_in_time_do_not_clash() -> void:
	setup(2.4)
	var theirs: SpecialDefinition = boss_special()
	runner.register_special(&"dummy", theirs)
	fire(player, special)
	run(6)
	fire(dummy, theirs)
	for i: int in 30:
		run(1)
		assert_false(runner.in_clash())
